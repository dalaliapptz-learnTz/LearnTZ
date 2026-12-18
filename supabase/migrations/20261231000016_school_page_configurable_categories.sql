-- Shared category catalogues keep school classification data configurable
-- without encoding a country's grade structure into account or curriculum logic.
begin;

create table public.school_category_catalog (
  code text primary key,
  label_en text not null,
  label_sw text not null,
  sort_order integer not null default 0,
  is_enabled boolean not null default true,
  updated_at timestamptz not null default now()
);
create table public.school_ownership_catalog (
  code text primary key,
  label_en text not null,
  label_sw text not null,
  sort_order integer not null default 0,
  is_enabled boolean not null default true,
  updated_at timestamptz not null default now()
);

insert into public.school_category_catalog(code,label_en,label_sw,sort_order) values
 ('early_childhood','Nursery / Early Childhood','Chekechea / Elimu ya Awali',10),
 ('primary','Primary','Msingi',20),
 ('secondary','Secondary','Sekondari',30),
 ('advanced_secondary','Advanced Secondary','Sekondari ya Juu',40),
 ('technical_vocational','Technical / Vocational','Ufundi / Stadi za Kazi',50),
 ('special_education','Special Education','Elimu Maalum',60),
 ('combined','Combined Institution','Taasisi Mchanganyiko',70),
 ('other','Other approved category','Aina nyingine iliyoidhinishwa',100)
on conflict(code) do update set label_en=excluded.label_en,label_sw=excluded.label_sw,sort_order=excluded.sort_order,is_enabled=true,updated_at=now();
insert into public.school_ownership_catalog(code,label_en,label_sw,sort_order) values
 ('government','Government','Serikali',10),
 ('private','Private','Binafsi',20),
 ('faith_based','Faith-based','Dini',30),
 ('community','Community','Jamii',40),
 ('non_profit','Non-profit','Shirika lisilo la faida',50),
 ('other','Other','Nyingine',100)
on conflict(code) do update set label_en=excluded.label_en,label_sw=excluded.label_sw,sort_order=excluded.sort_order,is_enabled=true,updated_at=now();

alter table public.school_pages add constraint school_pages_category_fk
  foreign key(school_category) references public.school_category_catalog(code) on update cascade on delete restrict;
alter table public.school_pages add constraint school_pages_ownership_fk
  foreign key(ownership_category) references public.school_ownership_catalog(code) on update cascade on delete restrict;

alter table public.school_category_catalog enable row level security;
alter table public.school_ownership_catalog enable row level security;
create policy school_category_catalog_read on public.school_category_catalog for select to anon,authenticated using(is_enabled);
create policy school_ownership_catalog_read on public.school_ownership_catalog for select to anon,authenticated using(is_enabled);
revoke all on public.school_category_catalog,public.school_ownership_catalog from public,anon,authenticated;
grant select on public.school_category_catalog,public.school_ownership_catalog to anon,authenticated;

commit;
