-- Categorie possedute dal budget: le predefinite (budget_id is null) diventano
-- puri template, mai visibili ai client. Alla creazione di un budget vengono
-- copiate al suo interno, cosi' ogni budget puo' modificarle/aggiungerne
-- liberamente senza il meccanismo copy-on-write di 0012 (che qui viene rimosso).
--
-- Reset voluto dei dati esistenti: TUTTE le categorie attuali (globali e di
-- budget) vengono eliminate e sostituite dai nuovi template; ogni budget
-- esistente ne riceve una copia e le sue spese confluiscono TUTTE nella copia
-- di "Finanza" (senza sottocategoria) — l'utente le ricategorizza poi a mano
-- dall'app. category_learning si svuota (in cascata: puntava a categorie
-- eliminate) e si rialimenta con le nuove scelte.
--
-- Autosufficiente: non richiede che 0012 sia stata applicata (guardie if exists).

-- 1. Il copy-on-write di 0012 non serve piu': la modifica di una categoria e'
--    sempre un UPDATE diretto sulla copia del budget.
drop function if exists public.fork_category(uuid, uuid, text, text, text);
drop index if exists idx_categories_budget_override;
alter table public.categories drop column if exists overrides_category_id;

-- 2. Sostituzione delle categorie: nuovi template, copia in ogni budget
--    esistente, spese sulla copia di Finanza, via le vecchie. In un unico
--    blocco atomico: gli id delle vecchie categorie vengono fotografati
--    all'inizio per non confonderle con le nuove (i nomi possono coincidere).
do $$
declare
  old_ids uuid[];
  b record;
  v_finanza uuid;
begin
  select coalesce(array_agg(id), '{}') into old_ids from public.categories;

  -- Nuovi template predefiniti, senza sottocategorie. I created_at scalati di
  -- 1 ms fissano l'ordine di presentazione (l'app ordina per created_at).
  insert into public.categories (budget_id, name, icon, color, created_at)
  select null, v.name, v.icon, v.color, now() + (v.ord * interval '1 millisecond')
  from (
    values
      (1,  'Finanza',      'euro',           '#16A34A'),
      (2,  'Casa',         'home',           '#0891B2'),
      (3,  'Multimedia',   'tv',             '#7C3AED'),
      (4,  'Auto',         'directions_car', '#2563EB'),
      (5,  'Viaggi',       'flight',         '#EA580C'),
      (6,  'Mobilità',     'directions_bus', '#0D9488'),
      (7,  'Salute',       'monitor_heart',  '#DC2626'),
      (8,  'Tempo libero', 'sports_esports', '#F59E0B'),
      (9,  'Bambini',      'child_care',     '#DB2777'),
      (10, 'Consumi',      'bolt',           '#CA8A04')
  ) as v (ord, name, icon, color);

  for b in select id from public.budgets loop
    -- Copia dei nuovi template nel budget (created_at preservato per l'ordine).
    insert into public.categories (budget_id, name, icon, color, created_at)
    select b.id, name, icon, color, created_at
    from public.categories
    where budget_id is null and not (id = any (old_ids));

    -- Tutte le spese del budget confluiscono nella sua copia di Finanza.
    select id into strict v_finanza
    from public.categories
    where budget_id = b.id and name = 'Finanza' and not (id = any (old_ids));

    update public.expenses
      set category_id = v_finanza, subcategory_id = null
      where budget_id = b.id;
  end loop;

  -- Via le vecchie categorie: nessuna spesa le referenzia piu' (la FK di
  -- expenses farebbe fallire la delete altrimenti, a protezione dei dati);
  -- sottocategorie e category_learning cadono in cascata.
  delete from public.categories where id = any (old_ids);
end $$;

-- 3. create_budget: oltre a budget e membership, copia i template nel nuovo
--    budget. I template non hanno sottocategorie per progetto, quindi non ne
--    vengono copiate. created_at preservato per l'ordine di presentazione.
create or replace function public.create_budget(p_name text)
returns public.budgets
language plpgsql
security definer
set search_path = public
as $$
declare
  new_budget public.budgets;
begin
  insert into public.budgets (name, invite_code)
  values (p_name, public.generate_invite_code())
  returning * into new_budget;

  insert into public.budget_members (budget_id, user_id)
  values (new_budget.id, auth.uid());

  insert into public.categories (budget_id, name, icon, color, created_at)
  select new_budget.id, name, icon, color, created_at
  from public.categories
  where budget_id is null;

  return new_budget;
end;
$$;

-- 4. I template restano nella tabella ma smettono di essere visibili ai client:
--    la select vale solo per le categorie del proprio budget. La copia in
--    create_budget non ne risente (security definer).
drop policy if exists "read global or own budget categories" on public.categories;
create policy "members can read budget categories"
  on public.categories for select
  using (
    exists (
      select 1 from public.budget_members
      where budget_members.budget_id = categories.budget_id
        and budget_members.user_id = auth.uid()
    )
  );

-- Update diretto delle categorie del proprio budget (ricreata qui cosi' la
-- migrazione vale anche se 0012 non era stata applicata).
drop policy if exists "members can update budget categories" on public.categories;
create policy "members can update budget categories"
  on public.categories for update
  using (
    budget_id is not null
    and exists (
      select 1 from public.budget_members
      where budget_members.budget_id = categories.budget_id
        and budget_members.user_id = auth.uid()
    )
  )
  with check (
    budget_id is not null
    and exists (
      select 1 from public.budget_members
      where budget_members.budget_id = categories.budget_id
        and budget_members.user_id = auth.uid()
    )
  );

drop policy if exists "read subcategories of visible categories" on public.subcategories;
create policy "read subcategories of budget categories"
  on public.subcategories for select
  using (
    exists (
      select 1
      from public.categories
      join public.budget_members
        on budget_members.budget_id = categories.budget_id
      where categories.id = subcategories.category_id
        and budget_members.user_id = auth.uid()
    )
  );

drop policy if exists "members can create subcategories for visible categories" on public.subcategories;
create policy "members can create subcategories for budget categories"
  on public.subcategories for insert
  with check (
    exists (
      select 1
      from public.categories
      join public.budget_members
        on budget_members.budget_id = categories.budget_id
      where categories.id = subcategories.category_id
        and budget_members.user_id = auth.uid()
    )
  );
