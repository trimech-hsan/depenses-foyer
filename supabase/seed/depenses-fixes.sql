-- Dépenses fixes mensuelles, ajoutées comme opérations récurrentes.
-- À exécuter UNE fois dans Supabase > SQL Editor, APRÈS avoir créé le foyer sur le site.
-- Le script prend le foyer le plus récent et son propriétaire.
-- Montants en euros, le 1er du mois ; les opérations du mois en cours
-- apparaissent à la prochaine ouverture du site. Total : 1922 € par mois.

do $$
declare
  hid uuid;
  owner uuid;
  acc_boursorama uuid;
  acc_sg uuid;
  acc_revolut uuid;
  acc_virement uuid;
  cat_logement uuid;
  cat_factures uuid;
  cat_transport uuid;
  cat_assurances uuid;
  cat_abonnements uuid;
  cat_famille uuid;
  start_on date := date_trunc('month', current_date)::date;
begin
  select h.id, h.created_by into hid, owner
  from public.households h order by h.created_at desc limit 1;
  if hid is null then
    raise exception 'Aucun foyer : créez d''abord votre foyer sur le site.';
  end if;
  if exists (select 1 from public.recurrences where household_id = hid and label = 'Loyer') then
    raise exception 'Les dépenses fixes ont déjà été ajoutées à ce foyer.';
  end if;

  -- Comptes (en euros)
  insert into public.accounts (household_id, name, kind, currency, owner_id)
  values (hid, 'Boursorama', 'bank', 'EUR', owner) returning id into acc_boursorama;
  insert into public.accounts (household_id, name, kind, currency, owner_id)
  values (hid, 'Société Générale', 'bank', 'EUR', owner) returning id into acc_sg;
  insert into public.accounts (household_id, name, kind, currency, owner_id)
  values (hid, 'Revolut', 'card', 'EUR', owner) returning id into acc_revolut;
  insert into public.accounts (household_id, name, kind, currency, owner_id)
  values (hid, 'Virements', 'bank', 'EUR', owner) returning id into acc_virement;

  -- Catégories : celles par défaut, plus trois nouvelles
  select id into cat_logement from public.categories where household_id = hid and name_fr = 'Logement' limit 1;
  select id into cat_factures from public.categories where household_id = hid and name_fr = 'Factures' limit 1;
  select id into cat_transport from public.categories where household_id = hid and name_fr = 'Transport' limit 1;
  insert into public.categories (household_id, name_fr, name_ar, kind, color, icon)
  values (hid, 'Assurances', 'التأمين', 'expense', '#4f46e5', 'heart') returning id into cat_assurances;
  insert into public.categories (household_id, name_fr, name_ar, kind, color, icon)
  values (hid, 'Abonnements', 'الاشتراكات', 'expense', '#9333ea', 'star') returning id into cat_abonnements;
  insert into public.categories (household_id, name_fr, name_ar, kind, color, icon)
  values (hid, 'Famille', 'العائلة', 'expense', '#be185d', 'heart') returning id into cat_famille;

  insert into public.recurrences
    (household_id, account_id, category_id, kind, amount, currency, label, day_of_month, next_on, paid_by, is_shared, created_by)
  values
    (hid, acc_virement,   cat_logement,    'expense', 1120, 'EUR', 'Loyer',             1, start_on, owner, true, owner),
    (hid, acc_boursorama, cat_factures,    'expense',   26, 'EUR', 'Internet',          1, start_on, owner, true, owner),
    (hid, acc_boursorama, cat_factures,    'expense',   20, 'EUR', 'Téléphones',        1, start_on, owner, true, owner),
    (hid, acc_sg,         cat_assurances,  'expense',   59, 'EUR', 'Assurance voiture', 1, start_on, owner, true, owner),
    (hid, acc_sg,         cat_assurances,  'expense',  105, 'EUR', 'Assurance Fadwa',   1, start_on, owner, true, owner),
    (hid, acc_revolut,    cat_factures,    'expense',   50, 'EUR', 'Électricité',       1, start_on, owner, true, owner),
    (hid, acc_boursorama, cat_transport,   'expense',   20, 'EUR', 'Navigo',            1, start_on, owner, true, owner),
    (hid, acc_revolut,    cat_abonnements, 'expense',   22, 'EUR', 'Claude',            1, start_on, owner, true, owner),
    (hid, acc_virement,   cat_famille,     'expense',  500, 'EUR', 'Fadwa',             1, start_on, owner, true, owner);
end;
$$;
