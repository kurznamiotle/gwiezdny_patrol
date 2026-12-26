-- Ranking trybu "Bez końca" w Gwiezdnym Patrolu.
-- Wklej całość w Supabase: SQL Editor -> New query -> Run. Można uruchomić ponownie, wyniki zostaną.
create table if not exists public.ranking (
  pilot text primary key check (pilot in ('maniek','monika','judka','kubi')),
  fala  integer not null default 0 check (fala between 0 and 999),
  statek smallint not null default 0 check (statek between 0 and 9),
  kiedy timestamptz
);
insert into public.ranking (pilot) values ('maniek'),('monika'),('judka'),('kubi') on conflict do nothing;

-- Każdy może czytać, nikt nie może zapisywać bezpośrednio do tabeli
alter table public.ranking enable row level security;
revoke all on public.ranking from anon, authenticated;
grant select on public.ranking to anon, authenticated;
drop policy if exists "ranking czyta kazdy" on public.ranking;
create policy "ranking czyta kazdy" on public.ranking for select to anon, authenticated using (true);

-- Jedyna droga zapisu: funkcja, która przyjmuje tylko lepszy wynik
create or replace function public.zglos_wynik(p_pilot text, p_fala integer, p_statek integer default 0)
returns setof public.ranking language plpgsql security definer set search_path = '' as $$
begin
  update public.ranking r set fala = p_fala, statek = p_statek, kiedy = now()
   where r.pilot = p_pilot and p_fala > r.fala and p_fala <= 999;
  return query select * from public.ranking;
end $$;
revoke execute on function public.zglos_wynik(text, integer, integer) from public;
grant execute on function public.zglos_wynik(text, integer, integer) to anon, authenticated;

-- Ranking załóg (Zagraj razem). Klucz: kody pilotów alfabetycznie, połączone plusem.
create table if not exists public.ranking_zalog (
  zaloga text primary key,
  fala integer not null default 0 check (fala between 0 and 999),
  kiedy timestamptz
);
insert into public.ranking_zalog (zaloga) values
 ('judka+kubi'),('judka+maniek'),('judka+monika'),('kubi+maniek'),('kubi+monika'),('maniek+monika'),
 ('judka+kubi+maniek'),('judka+kubi+monika'),('judka+maniek+monika'),('kubi+maniek+monika'),
 ('judka+kubi+maniek+monika') on conflict do nothing;
alter table public.ranking_zalog enable row level security;
revoke all on public.ranking_zalog from anon, authenticated;
grant select on public.ranking_zalog to anon, authenticated;
drop policy if exists "zalogi czyta kazdy" on public.ranking_zalog;
create policy "zalogi czyta kazdy" on public.ranking_zalog for select to anon, authenticated using (true);
create or replace function public.zglos_zaloge(p_zaloga text, p_fala integer)
returns setof public.ranking_zalog language plpgsql security definer set search_path = '' as $$
begin
  update public.ranking_zalog r set fala = p_fala, kiedy = now()
   where r.zaloga = p_zaloga and p_fala > r.fala and p_fala <= 999;
  return query select * from public.ranking_zalog;
end $$;
revoke execute on function public.zglos_zaloge(text, integer) from public;
grant execute on function public.zglos_zaloge(text, integer) to anon, authenticated;

-- Dowolne imiona pilotów (do 10 znaków, małymi literami). Nowe wpisy tworzą funkcje, z limitem liczby wierszy.
alter table public.ranking drop constraint if exists ranking_pilot_check;
alter table public.ranking add constraint ranking_pilot_check check (pilot ~ '^[[:alnum:]][[:alnum:] -]{0,9}$');
create or replace function public.zglos_wynik(p_pilot text, p_fala integer, p_statek integer default 0)
returns setof public.ranking language plpgsql security definer set search_path = '' as $$
declare k text := lower(btrim(p_pilot));
begin
  if p_fala between 1 and 999 and p_statek between 0 and 9 and k ~ '^[[:alnum:]][[:alnum:] -]{0,9}$' then
    update public.ranking r set fala = p_fala, statek = p_statek, kiedy = now() where r.pilot = k and p_fala > r.fala;
    if not found and (select count(*) from public.ranking) < 200 then
      insert into public.ranking (pilot, fala, statek, kiedy) values (k, p_fala, p_statek, now()) on conflict do nothing;
    end if;
  end if;
  return query select * from public.ranking r order by r.fala desc limit 100;
end $$;
alter table public.ranking_zalog drop constraint if exists ranking_zalog_zaloga_check;
alter table public.ranking_zalog add constraint ranking_zalog_zaloga_check check (zaloga ~ '^[[:alnum:]][[:alnum:] -]{0,9}(\+[[:alnum:]][[:alnum:] -]{0,9}){1,3}$');
create or replace function public.zglos_zaloge(p_zaloga text, p_fala integer)
returns setof public.ranking_zalog language plpgsql security definer set search_path = '' as $$
declare k text := lower(p_zaloga);
begin
  if p_fala between 1 and 999 and k ~ '^[[:alnum:]][[:alnum:] -]{0,9}(\+[[:alnum:]][[:alnum:] -]{0,9}){1,3}$' then
    update public.ranking_zalog r set fala = p_fala, kiedy = now() where r.zaloga = k and p_fala > r.fala;
    if not found and (select count(*) from public.ranking_zalog) < 400 then
      insert into public.ranking_zalog (zaloga, fala, kiedy) values (k, p_fala, now()) on conflict do nothing;
    end if;
  end if;
  return query select * from public.ranking_zalog r order by r.fala desc limit 100;
end $$;
