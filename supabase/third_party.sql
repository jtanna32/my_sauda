-- Third party (co-broker) on a sauda. Run once in the SQL editor.
-- Adds the columns and re-creates create_sauda / update_sauda with two optional inputs.
begin;

alter table public.saudas
  add column if not exists third_party_id uuid references public.parties (id),
  add column if not exists third_party_side_brokerage numeric not null default 0;

create index if not exists saudas_third_party_idx on public.saudas (third_party_id);

drop function if exists public.create_sauda(
  date, uuid, numeric, uuid, numeric, text, uuid, uuid, numeric, numeric, boolean,
  text, numeric, text, text, text, text, text, text);

drop function if exists public.update_sauda(
  uuid, date, uuid, numeric, uuid, numeric, text, uuid, uuid, numeric, numeric, boolean,
  text, numeric, text, text, text, text, text, text);

create or replace function public.create_sauda(
  p_sauda_date date,
  p_item_id uuid,
  p_quantity numeric,
  p_unit_id uuid,
  p_total_kg numeric,
  p_rate_per_quintal text,
  p_buyer_party_id uuid,
  p_seller_party_id uuid,
  p_buyer_side_brokerage numeric,
  p_seller_side_brokerage numeric,
  p_send_to_parties boolean,
  p_bag_type text default null,
  p_number_of_bags numeric default null,
  p_quantity_remarks text default null,
  p_specification text default null,
  p_loading_condition text default null,
  p_payment_condition text default null,
  p_delivery_address text default null,
  p_additional_remarks text default null,
  p_third_party_id uuid default null,
  p_third_party_side_brokerage numeric default 0
)
returns saudas
language plpgsql
security definer
as $function$
declare
  new_sauda public.saudas;
  generated_sauda_number text;
begin

  if p_buyer_party_id = p_seller_party_id then
    raise exception 'Buyer and Seller cannot be same';
  end if;

  if p_third_party_id is not null then
    if p_third_party_id = p_buyer_party_id or p_third_party_id = p_seller_party_id then
      raise exception 'Third party must be different from the buyer and the seller';
    end if;
    if not exists (
      select 1 from public.parties
      where id = p_third_party_id and user_id = auth.uid()
    ) then
      raise exception 'Third party not found';
    end if;
  end if;

  generated_sauda_number := generate_sauda_number(auth.uid());

  insert into public.saudas (
    user_id, sauda_number, sauda_date, item_id, quantity, unit_id, total_kg,
    bag_type, number_of_bags, rate_per_quintal, buyer_party_id, seller_party_id,
    buyer_side_brokerage, seller_side_brokerage, quantity_remarks, specification,
    loading_condition, payment_condition, delivery_address, additional_remarks,
    send_to_parties, third_party_id, third_party_side_brokerage
  )
  values (
    auth.uid(), generated_sauda_number, p_sauda_date, p_item_id, p_quantity, p_unit_id, p_total_kg,
    p_bag_type, p_number_of_bags, p_rate_per_quintal, p_buyer_party_id, p_seller_party_id,
    p_buyer_side_brokerage, p_seller_side_brokerage, p_quantity_remarks, p_specification,
    p_loading_condition, p_payment_condition, p_delivery_address, p_additional_remarks,
    p_send_to_parties, p_third_party_id,
    case when p_third_party_id is null then 0 else coalesce(p_third_party_side_brokerage, 0) end
  )
  returning * into new_sauda;

  return new_sauda;

end;
$function$;

create or replace function public.update_sauda(
  p_sauda_id uuid,
  p_sauda_date date,
  p_item_id uuid,
  p_quantity numeric,
  p_unit_id uuid,
  p_total_kg numeric,
  p_rate_per_quintal text,
  p_buyer_party_id uuid,
  p_seller_party_id uuid,
  p_buyer_side_brokerage numeric,
  p_seller_side_brokerage numeric,
  p_send_to_parties boolean,
  p_bag_type text default null,
  p_number_of_bags numeric default null,
  p_quantity_remarks text default null,
  p_specification text default null,
  p_loading_condition text default null,
  p_payment_condition text default null,
  p_delivery_address text default null,
  p_additional_remarks text default null,
  p_third_party_id uuid default null,
  p_third_party_side_brokerage numeric default 0
)
returns saudas
language plpgsql
security definer
as $function$
declare
  updated_sauda public.saudas;
begin

  if p_buyer_party_id = p_seller_party_id then
    raise exception 'Buyer and Seller cannot be same';
  end if;

  if p_third_party_id is not null then
    if p_third_party_id = p_buyer_party_id or p_third_party_id = p_seller_party_id then
      raise exception 'Third party must be different from the buyer and the seller';
    end if;
    if not exists (
      select 1 from public.parties
      where id = p_third_party_id and user_id = auth.uid()
    ) then
      raise exception 'Third party not found';
    end if;
  end if;

  update public.saudas
  set
    sauda_date = p_sauda_date,
    item_id = p_item_id,
    quantity = p_quantity,
    unit_id = p_unit_id,
    total_kg = p_total_kg,
    rate_per_quintal = p_rate_per_quintal,
    bag_type = p_bag_type,
    number_of_bags = p_number_of_bags,
    buyer_party_id = p_buyer_party_id,
    seller_party_id = p_seller_party_id,
    buyer_side_brokerage = p_buyer_side_brokerage,
    seller_side_brokerage = p_seller_side_brokerage,
    quantity_remarks = p_quantity_remarks,
    specification = p_specification,
    loading_condition = p_loading_condition,
    payment_condition = p_payment_condition,
    delivery_address = p_delivery_address,
    additional_remarks = p_additional_remarks,
    send_to_parties = p_send_to_parties,
    third_party_id = p_third_party_id,
    third_party_side_brokerage =
      case when p_third_party_id is null then 0 else coalesce(p_third_party_side_brokerage, 0) end,
    updated_at = now()
  where id = p_sauda_id
    and user_id = auth.uid()
  returning * into updated_sauda;

  return updated_sauda;

end;
$function$;

revoke all on function public.create_sauda(
  date, uuid, numeric, uuid, numeric, text, uuid, uuid, numeric, numeric, boolean,
  text, numeric, text, text, text, text, text, text, uuid, numeric) from public;
grant execute on function public.create_sauda(
  date, uuid, numeric, uuid, numeric, text, uuid, uuid, numeric, numeric, boolean,
  text, numeric, text, text, text, text, text, text, uuid, numeric) to authenticated;

revoke all on function public.update_sauda(
  uuid, date, uuid, numeric, uuid, numeric, text, uuid, uuid, numeric, numeric, boolean,
  text, numeric, text, text, text, text, text, text, uuid, numeric) from public;
grant execute on function public.update_sauda(
  uuid, date, uuid, numeric, uuid, numeric, text, uuid, uuid, numeric, numeric, boolean,
  text, numeric, text, text, text, text, text, text, uuid, numeric) to authenticated;

notify pgrst, 'reload schema';

commit;
