-- PCP Estamparia DTF — banco no Supabase.
-- Cole tudo no "SQL Editor" do seu projeto Supabase e clique em "Run". Pode rodar de novo sem problema.
--
-- Cada coleção do app é uma tabela (id text, data jsonb, updated_at).
-- Quem pode o quê:
--   * sócios (perfis.papel = 'socio'): tudo;
--   * operador: lê e grava a produção (pedidos, operações, estoque, marcos e tiras do filme);
--     só lê máquinas, etapas, turno e operadores; NÃO vê produtos e mockups (têm preço), clientes, datas comerciais nem o financeiro.

-- ------------------------------------------------------------------ perfis
create table if not exists public.perfis (
  id uuid primary key references auth.users (id) on delete cascade,
  nome text not null default '',
  papel text not null default 'operador' check (papel in ('socio', 'operador'))
);
alter table public.perfis enable row level security;

create or replace function public.is_socio() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.perfis where id = auth.uid() and papel = 'socio');
$$;

drop policy if exists perfis_ler on public.perfis;
create policy perfis_ler on public.perfis for select to authenticated
  using (id = auth.uid() or public.is_socio());
drop policy if exists perfis_socios on public.perfis;
create policy perfis_socios on public.perfis for all to authenticated
  using (public.is_socio()) with check (public.is_socio());

-- ------------------------------------------------------------------ tabelas do app
do $$
declare
  t text;
  producao text[] := array['pedidos', 'ops', 'itens_estoque', 'movimentos', 'marcos', 'tiras'];
  cadastro text[] := array['config', 'operadores', 'maquinas', 'etapas'];
  restritas text[] := array['produtos', 'clientes', 'datas_comerciais', 'fin_despesas', 'fin_vendas', 'fin_custos', 'fin_config', 'mockups'];
begin
  foreach t in array producao || cadastro || restritas loop
    execute format('create table if not exists public.%I (
      id text primary key,
      data jsonb not null default ''{}''::jsonb,
      updated_at timestamptz not null default now()
    )', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('alter table public.%I replica identity full', t);
    execute format('drop policy if exists ler on public.%I', t);
    execute format('drop policy if exists gravar on public.%I', t);
    execute format('drop policy if exists alterar on public.%I', t);
    execute format('drop policy if exists apagar on public.%I', t);
  end loop;

  -- Produção: todos leem e gravam; só sócios apagam (exceto operações e movimentos, que o app refaz).
  foreach t in array producao loop
    execute format('create policy ler on public.%I for select to authenticated using (true)', t);
    execute format('create policy gravar on public.%I for insert to authenticated with check (true)', t);
    execute format('create policy alterar on public.%I for update to authenticated using (true) with check (true)', t);
    if t in ('ops', 'movimentos', 'marcos') then
      execute format('create policy apagar on public.%I for delete to authenticated using (true)', t);
    else
      execute format('create policy apagar on public.%I for delete to authenticated using (public.is_socio())', t);
    end if;
  end loop;

  -- Cadastro da fábrica: todos leem; só sócios mudam.
  foreach t in array cadastro loop
    execute format('create policy ler on public.%I for select to authenticated using (true)', t);
    execute format('create policy gravar on public.%I for insert to authenticated with check (public.is_socio())', t);
    execute format('create policy alterar on public.%I for update to authenticated using (public.is_socio()) with check (public.is_socio())', t);
    execute format('create policy apagar on public.%I for delete to authenticated using (public.is_socio())', t);
  end loop;

  -- Clientes, datas comerciais, financeiro e mockups (têm o preço do orçamento): só sócios.
  foreach t in array restritas loop
    execute format('create policy ler on public.%I for select to authenticated using (public.is_socio())', t);
    execute format('create policy gravar on public.%I for insert to authenticated with check (public.is_socio())', t);
    execute format('create policy alterar on public.%I for update to authenticated using (public.is_socio()) with check (public.is_socio())', t);
    execute format('create policy apagar on public.%I for delete to authenticated using (public.is_socio())', t);
  end loop;

  -- Tempo real: o app atualiza sozinho quando alguém muda algo.
  foreach t in array producao || cadastro || restritas loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ------------------------------------------------------------------ arquivos dos mockups (Storage)
-- Bucket privado com os logos, as artes dos pedidos e das peças de estoque e as prévias. Quem está logado lê; só sócios gravam, trocam e apagam.
insert into storage.buckets (id, name, public) values ('mockups', 'mockups', false)
on conflict (id) do update set public = false;

drop policy if exists mockups_ler on storage.objects;
create policy mockups_ler on storage.objects for select to authenticated
  using (bucket_id = 'mockups');
drop policy if exists mockups_gravar on storage.objects;
create policy mockups_gravar on storage.objects for insert to authenticated
  with check (bucket_id = 'mockups' and public.is_socio());
drop policy if exists mockups_alterar on storage.objects;
create policy mockups_alterar on storage.objects for update to authenticated
  using (bucket_id = 'mockups' and public.is_socio()) with check (bucket_id = 'mockups' and public.is_socio());
drop policy if exists mockups_apagar on storage.objects;
create policy mockups_apagar on storage.objects for delete to authenticated
  using (bucket_id = 'mockups' and public.is_socio());

-- ------------------------------------------------------------------ usuários
-- 1) Crie as contas em Authentication > Users > "Add user" (e-mail e senha),
--    uma para cada sócio e uma para o operador.
-- 2) Depois rode, trocando os e-mails:
--
-- insert into public.perfis (id, nome, papel)
-- select id, 'Nome do Sócio 1', 'socio' from auth.users where email = 'socio1@exemplo.com'
-- on conflict (id) do update set nome = excluded.nome, papel = excluded.papel;
--
-- insert into public.perfis (id, nome, papel)
-- select id, 'Nome do Sócio 2', 'socio' from auth.users where email = 'socio2@exemplo.com'
-- on conflict (id) do update set nome = excluded.nome, papel = excluded.papel;
--
-- insert into public.perfis (id, nome, papel)
-- select id, 'Nome do Sócio 3', 'socio' from auth.users where email = 'socio3@exemplo.com'
-- on conflict (id) do update set nome = excluded.nome, papel = excluded.papel;
--
-- insert into public.perfis (id, nome, papel)
-- select id, 'Murilo Couto', 'operador' from auth.users where email = 'operador@exemplo.com'
-- on conflict (id) do update set nome = excluded.nome, papel = excluded.papel;
--
-- Quem não tiver perfil entra como operador.
