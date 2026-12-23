-- Madina : structure de la base (à exécuter une seule fois sur un projet Supabase vide)
create table public.profiles(
 id uuid primary key references auth.users on delete cascade,
 name text not null check(char_length(name) between 1 and 60),
 role text not null check(role in ('f','c','r')),
 city text not null);
create table public.contacts(
 id uuid primary key references public.profiles on delete cascade,
 phone text not null default '');
create table public.listings(
 id bigint generated always as identity primary key,
 owner uuid not null default auth.uid() references public.profiles on delete cascade,
 buyer uuid references public.profiles on delete set null,
 kind text not null check(kind in ('raw','lot')),
 category text not null check(category in ('Plastique','Métal','Pain sec','Carton','Vêtements','Huile de cuisson','Huile moteur')),
 quantity numeric not null check(quantity>0),
 city text not null,
 price numeric not null check(price>=0),
 offer numeric check(offer>=0),
 status text not null check(status in ('libre','offre','accepte','stock','trie','vente','vendu')),
 created_at timestamptz not null default now(),
 payment text check(payment in ('carte','livraison')),
 paid boolean not null default false);
create index on public.listings(owner);
create index on public.listings(buyer);
create index on public.listings(status);

create function public.new_user() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.profiles values(new.id,new.raw_user_meta_data->>'name',new.raw_user_meta_data->>'role',new.raw_user_meta_data->>'city');
 insert into public.contacts values(new.id,coalesce(new.raw_user_meta_data->>'phone',''));
 return new;
end $$;
create trigger on_signup after insert on auth.users for each row execute function public.new_user();

alter table public.profiles enable row level security;
alter table public.contacts enable row level security;
alter table public.listings enable row level security;
revoke all on public.profiles, public.contacts, public.listings from anon, authenticated;
grant select on public.profiles, public.contacts to authenticated;
grant select, delete on public.listings to authenticated;
grant insert(kind,category,quantity,city,price,status) on public.listings to authenticated;

create policy p_read on public.profiles for select to authenticated using(true);
create policy c_read on public.contacts for select to authenticated using(
 id=(select auth.uid()) or exists(select 1 from public.listings l where l.status not in ('libre','offre','vente')
 and ((l.owner=(select auth.uid()) and l.buyer=contacts.id) or (l.buyer=(select auth.uid()) and l.owner=contacts.id))));
create policy l_read on public.listings for select to authenticated using(
 owner=(select auth.uid()) or buyer=(select auth.uid())
 or (status='libre' and exists(select 1 from public.profiles where id=(select auth.uid()) and role='c'))
 or (status='vente' and exists(select 1 from public.profiles where id=(select auth.uid()) and role='r')));
create policy l_add on public.listings for insert to authenticated with check(
 owner=(select auth.uid()) and buyer is null and offer is null and kind='raw' and status='libre'
 and exists(select 1 from public.profiles where id=(select auth.uid()) and role='f'));
create policy l_del on public.listings for delete to authenticated using(owner=(select auth.uid()) and status='libre');

create function public.act(p_id bigint, p_action text, p_price numeric default null, p_payment text default null) returns void language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); r text; n int;
begin
 select role into r from public.profiles where id=me;
 if p_action in ('offer','buy') and (p_payment is null or p_payment not in ('carte','livraison')) then raise exception 'Choisissez un mode de paiement'; end if;
 if p_action='offer' and r='c' and p_price>=0 then
  update public.listings set buyer=me, offer=p_price, payment=p_payment, status='offre' where id=p_id and kind='raw' and status='libre';
 elsif p_action='accept' then
  update public.listings set status='accepte' where id=p_id and owner=me and status='offre';
 elsif p_action='refuse' then
  update public.listings set status='libre', buyer=null, offer=null, payment=null where id=p_id and owner=me and status='offre';
 elsif p_action='pickup' then
  update public.listings set status='stock' where id=p_id and buyer=me and status='accepte';
 elsif p_action='buy' and r='r' then
  update public.listings set status='vendu', buyer=me, payment=p_payment where id=p_id and kind='lot' and status='vente';
 elsif p_action='paid' then
  update public.listings set paid=true where id=p_id and owner=me and payment='livraison' and not paid and status in ('stock','trie','vendu');
 else raise exception 'Action non autorisée';
 end if;
 get diagnostics n=row_count;
 if n=0 then raise exception 'Cette annonce n''est plus disponible'; end if;
end $$;

create function public.sort_stock(p_category text, p_price numeric, p_loss numeric) returns void language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); total numeric; c text;
begin
 select city into c from public.profiles where id=me and role='c';
 if c is null or p_price is null or p_price<=0 or p_loss is null or p_loss<0 or p_loss>90 then raise exception 'Valeurs non valides'; end if;
 with s as (update public.listings set status='trie' where buyer=me and status='stock' and category=p_category returning quantity)
 select sum(quantity) into total from s;
 if total is null then raise exception 'Stock vide'; end if;
 insert into public.listings(owner,kind,category,quantity,city,price,status)
 values(me,'lot',p_category,round(total*(1-p_loss/100),2),c,p_price,'vente');
end $$;

revoke execute on function public.new_user() from public, anon, authenticated;
revoke execute on function public.act(bigint,text,numeric,text), public.sort_stock(text,numeric,numeric) from public, anon;
grant execute on function public.act(bigint,text,numeric,text), public.sort_stock(text,numeric,numeric) to authenticated;
