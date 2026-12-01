begin;

alter table public.memberships
  add column if not exists recurring_charge_override_cents integer
  check (recurring_charge_override_cents is null or recurring_charge_override_cents > 0);

comment on column public.memberships.recurring_charge_override_cents is
  'Importe final excepcional para cada cuota recurrente. Nulo para la tarifa ordinaria.';

create or replace function public.enforce_membership_recurring_override()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  override_cents integer;
begin
  if new.charge_kind <> 'recurring' then
    return new;
  end if;

  select m.recurring_charge_override_cents
    into override_cents
  from public.memberships m
  where m.id = new.membership_id;

  if override_cents is not null then
    new.calculated_amount_cents := override_cents;
    new.approved_amount_cents := override_cents;
    new.discount_cents := 0;
    new.calculation_snapshot := coalesce(new.calculation_snapshot, '{}'::jsonb)
      || jsonb_build_object(
        'recurring_charge_override_cents', override_cents,
        'persistent_exception', true
      );
  end if;

  return new;
end;
$$;

revoke all on function public.enforce_membership_recurring_override() from public, anon, authenticated;

drop trigger if exists enforce_membership_recurring_override
  on public.billing_charge_drafts;

create trigger enforce_membership_recurring_override
before insert or update of membership_id, charge_kind,
  calculated_amount_cents, approved_amount_cents
on public.billing_charge_drafts
for each row
execute function public.enforce_membership_recurring_override();

update public.memberships
set recurring_charge_override_cents = 2100,
    billing_updated_at = now()
where id in (
  '91c0fea6-6ff3-43e0-b478-aa827be79b95',
  '5bdd6a9c-404a-42f8-9a43-877f1f29e29f',
  '59640bab-58fd-48c9-b7d6-fb3cc8a736b3'
);

update public.billing_charge_drafts
set calculated_amount_cents = 2100,
    approved_amount_cents = 2100,
    discount_cents = 0,
    override_reason = 'Excepción individual familia Monfort: 21 € mensuales, no reutilizable.',
    calculation_snapshot = coalesce(calculation_snapshot, '{}'::jsonb)
      || jsonb_build_object(
        'recurring_charge_override_cents', 2100,
        'persistent_exception', true,
        'exception_family', 'Monfort'
      ),
    updated_at = now()
where membership_id in (
  '91c0fea6-6ff3-43e0-b478-aa827be79b95',
  '5bdd6a9c-404a-42f8-9a43-877f1f29e29f',
  '59640bab-58fd-48c9-b7d6-fb3cc8a736b3'
)
  and charge_kind = 'recurring'
  and scheduled_for >= date '2026-12-01'
  and status in ('awaiting_admin', 'approved', 'checkout_pending', 'failed');

insert into public.audit_log(actor_id, entity_type, entity_id, action, metadata)
select null, 'membership', m.id, 'recurring_override_set',
  jsonb_build_object(
    'amount_cents', 2100,
    'reason', 'Excepción individual familia Monfort, mensualidad equivalente a tarifa trimestral con reducción familiar.',
    'applies_from', '2026-12-01',
    'non_reusable_exception', true
  )
from public.memberships m
where m.id in (
  '91c0fea6-6ff3-43e0-b478-aa827be79b95',
  '5bdd6a9c-404a-42f8-9a43-877f1f29e29f',
  '59640bab-58fd-48c9-b7d6-fb3cc8a736b3'
);

commit;
