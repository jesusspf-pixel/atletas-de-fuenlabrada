alter table public.athletes
  add column if not exists is_test_account boolean not null default false;

comment on column public.athletes.is_test_account is
  'Cuenta técnica o de demostración: puede permanecer activa, pero no forma parte del padrón real del club.';

update public.athletes
set is_test_account = true,
    updated_at = now()
where id in (
  '3c134ea0-f76c-40da-950d-c4290047dba7',
  '34866576-51cf-439d-a951-43a528bb6183',
  '7f4ccafb-f4fd-4097-ac45-89761a03c253'
);

create index if not exists athletes_active_roster_idx
  on public.athletes (club_status, is_test_account)
  where club_status = 'active';
