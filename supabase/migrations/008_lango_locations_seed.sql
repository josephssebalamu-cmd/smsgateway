-- Lango sub-region seed for the current public.lango_* schema.
-- Districts, subcounties, and supplied ward/parish rows are idempotent.

insert into public.lango_districts (name)
select seed.name
from (values
  ('Alebtong'), ('Amolatar'), ('Amuria'), ('Apac'), ('Dokolo'),
  ('Kaberamaido'), ('Kole'), ('Kwania'), ('Lira'), ('Otuke'), ('Oyam')
) as seed(name)
where not exists (
  select 1 from public.lango_districts district
  where district.name = seed.name
);

insert into public.lango_subcounties (district_id, name)
select district.id, seed.name
from (values
  ('Alebtong','Alebtong Town Council'),('Alebtong','Adwir'),('Alebtong','Amugu'),
  ('Alebtong','Anara'),('Alebtong','Awei'),('Alebtong','Omoro'),('Alebtong','Apala'),
  ('Alebtong','Akokoro'),('Alebtong','Aloi'),('Alebtong','Abako'),
  ('Amolatar','Amolatar Town Council'),('Amolatar','Agikdak'),('Amolatar','Arwotcek'),
  ('Amolatar','Etam'),('Amolatar','Namasale'),('Amolatar','Aputi'),('Amolatar','Awelo'),
  ('Amolatar','Namasale TC'),('Amolatar','Kyoga'),
  ('Amuria','Amuria Town Council'),('Amuria','Kuju'),('Amuria','Wera'),('Amuria','Asamuk'),
  ('Amuria','Orungo'),('Amuria','Morungatuny'),('Amuria','Abarilela'),('Amuria','Acowa'),
  ('Amuria','Apeduru'),('Amuria','Obalanga'),('Amuria','Ogolai'),('Amuria','Akatiti'),
  ('Amuria','Wera TC'),
  ('Apac','Apac Town Council'),('Apac','Aduku'),('Apac','Ibuje'),('Apac','Akokoro'),
  ('Apac','Chegere'),('Apac','Apac'),('Apac','Aduku TC'),('Apac','Atik'),
  ('Apac','Ibung'),('Apac','Namokora'),('Apac','Ongongo'),
  ('Dokolo','Dokolo Town Council'),('Dokolo','Batta'),('Dokolo','Kangai'),('Dokolo','Kwera'),
  ('Dokolo','Okwongodul'),('Dokolo','Adeknino'),('Dokolo','Agwata'),('Dokolo','Amwoma'),
  ('Dokolo','Dokolo'),('Dokolo','Kabula'),('Dokolo','Kangai TC'),
  ('Kaberamaido','Kaberamaido Town Council'),('Kaberamaido','Ochero'),('Kaberamaido','Bululu'),
  ('Kaberamaido','Kalaki'),('Kaberamaido','Kobulubulu'),('Kaberamaido','Apeleun'),
  ('Kaberamaido','Kaberamaido'),('Kaberamaido','Alwa'),('Kaberamaido','Kakure'),
  ('Kaberamaido','Kalaki TC'),
  ('Kole','Kole Town Council'),('Kole','Ayer'),('Kole','Aboke'),('Kole','Akalo'),
  ('Kole','Bala'),('Kole','Okwerodot'),('Kole','Aboke TC'),('Kole','Alito'),
  ('Kwania','Kwania Town Council'),('Kwania','Chawente'),('Kwania','Inomo'),
  ('Kwania','Nambieso'),('Kwania','Ibuje'),('Kwania','Aduku'),('Kwania','Aduku TC'),
  ('Kwania','Akali'),
  ('Lira','Lira City'),('Lira','Lira Town Council'),('Lira','Adekokwok'),('Lira','Barlwala'),
  ('Lira','Ogur'),('Lira','Wiodyek'),('Lira','Adyel'),('Lira','Agali'),('Lira','Agweng'),
  ('Lira','Aromo'),('Lira','Barr'),('Lira','Erute'),('Lira','Itek'),('Lira','Ojwang'),
  ('Otuke','Otuke Town Council'),('Otuke','Adwari'),('Otuke','Ogwete'),('Otuke','Okwang'),
  ('Otuke','Olilim'),('Otuke','Orum'),('Otuke','Ogor'),('Otuke','Alango'),
  ('Oyam','Oyam Town Council'),('Oyam','Aber'),('Oyam','Iceme'),('Oyam','Minakulu'),
  ('Oyam','Ngai'),('Oyam','Kamdini'),('Oyam','Aduku'),('Oyam','Otwal'),
  ('Oyam','Myene'),('Oyam','Oyam')
) as seed(district_name, name)
join public.lango_districts district
  on district.name = seed.district_name
where not exists (
  select 1 from public.lango_subcounties subcounty
  where subcounty.district_id = district.id
    and subcounty.name = seed.name
);

insert into public.lango_parishes (subcounty_id, name)
select subcounty.id, seed.name
from (values
  ('Lira','Lira City','Adyel Ward'),('Lira','Lira City','Central Ward'),
  ('Lira','Lira City','Railway Ward'),('Lira','Lira City','Obanga Ber'),
  ('Lira','Adekokwok','Adekokwok'),('Lira','Adekokwok','Ojwang'),
  ('Lira','Ogur','Ogur'),('Lira','Barlwala','Barlwala'),
  ('Alebtong','Alebtong Town Council','Central'),('Alebtong','Alebtong Town Council','Awei'),
  ('Alebtong','Adwir','Adwir'),('Alebtong','Amugu','Amugu'),
  ('Amolatar','Amolatar Town Council','Central'),('Amolatar','Agikdak','Agikdak'),
  ('Amolatar','Namasale','Namasale'),
  ('Amuria','Amuria Town Council','Central'),('Amuria','Kuju','Kuju'),('Amuria','Wera','Wera'),
  ('Apac','Apac Town Council','Central'),('Apac','Aduku','Aduku'),('Apac','Ibuje','Ibuje'),
  ('Dokolo','Dokolo Town Council','Central'),('Dokolo','Dokolo Town Council','Batta'),
  ('Dokolo','Kangai','Kangai'),('Dokolo','Kwera','Kwera'),
  ('Kaberamaido','Kaberamaido Town Council','Central'),
  ('Kaberamaido','Ochero','Ochero'),('Kaberamaido','Bululu','Bululu'),
  ('Kole','Kole Town Council','Central'),('Kole','Ayer','Ayer'),('Kole','Aboke','Aboke'),
  ('Kwania','Kwania Town Council','Central'),('Kwania','Chawente','Chawente'),
  ('Kwania','Inomo','Inomo'),('Kwania','Nambieso','Nambieso'),
  ('Otuke','Otuke Town Council','Central Ward'),('Otuke','Otuke Town Council','Otuke Ward'),
  ('Otuke','Adwari','Adwari'),('Otuke','Ogwete','Ogwete'),('Otuke','Okwang','Okwang'),
  ('Otuke','Olilim','Olilim'),('Otuke','Orum','Orum'),('Otuke','Ogor','Ogor'),
  ('Otuke','Alango','Alango'),
  ('Oyam','Oyam Town Council','Central'),('Oyam','Aber','Aber'),('Oyam','Iceme','Iceme'),
  ('Oyam','Minakulu','Minakulu'),('Oyam','Ngai','Ngai'),('Oyam','Kamdini','Kamdini')
) as seed(district_name, subcounty_name, name)
join public.lango_districts district
  on district.name = seed.district_name
join public.lango_subcounties subcounty
  on subcounty.district_id = district.id
 and subcounty.name = seed.subcounty_name
where not exists (
  select 1 from public.lango_parishes parish
  where parish.subcounty_id = subcounty.id
    and parish.name = seed.name
);
