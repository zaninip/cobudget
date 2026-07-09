-- Eliminazione e rinomina di categorie e sottocategorie da "Gestione categorie":
-- finora su categories/subcategories non esisteva alcuna policy di delete (e su
-- subcategories nemmeno di update), quindi i client non potevano cancellare o
-- rinominare nulla. Qui si aggiungono solo le policy RLS: la protezione dei
-- dati resta nelle FK di expenses verso categories e subcategories, che sono
-- senza ON DELETE (0003) e quindi fanno fallire con 23503 la cancellazione di
-- una riga ancora assegnata a qualche spesa; l'app traduce quell'errore nel
-- popup "categoria in uso". La rinomina invece non tocca le spese: puntano
-- alla riga via id e mostrano il nuovo nome automaticamente.
--
-- Le sottocategorie di una categoria eliminata cadono in cascata (FK di 0003):
-- le azioni referenziali non passano dalle RLS, quindi la cascata funziona
-- anche senza policy dedicata.

drop policy if exists "members can delete budget categories" on public.categories;
create policy "members can delete budget categories"
  on public.categories for delete
  using (
    budget_id is not null
    and exists (
      select 1 from public.budget_members
      where budget_members.budget_id = categories.budget_id
        and budget_members.user_id = auth.uid()
    )
  );

drop policy if exists "members can delete subcategories of budget categories" on public.subcategories;
create policy "members can delete subcategories of budget categories"
  on public.subcategories for delete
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

drop policy if exists "members can update subcategories of budget categories" on public.subcategories;
create policy "members can update subcategories of budget categories"
  on public.subcategories for update
  using (
    exists (
      select 1
      from public.categories
      join public.budget_members
        on budget_members.budget_id = categories.budget_id
      where categories.id = subcategories.category_id
        and budget_members.user_id = auth.uid()
    )
  )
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
