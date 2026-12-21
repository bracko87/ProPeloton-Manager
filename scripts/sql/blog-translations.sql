begin;
alter table public.ppm_blog_entries add column translations jsonb not null default '{}'::jsonb check (jsonb_typeof(translations) = 'object');
update public.ppm_blog_entries set translations = '{
"de":{"title":"Offizieller Start","body":"ProPeloton Manager wurde offiziell veröffentlicht."},
"fr":{"title":"Lancement officiel","body":"ProPeloton Manager a été officiellement lancé."},
"es":{"title":"Lanzamiento oficial","body":"ProPeloton Manager se lanzó oficialmente."},
"it":{"title":"Lancio ufficiale","body":"ProPeloton Manager è stato lanciato ufficialmente."},
"ru":{"title":"Официальный запуск","body":"Состоялся официальный запуск ProPeloton Manager."},
"hr":{"title":"Službeno lansiranje","body":"ProPeloton Manager službeno je pokrenut."},
"sr":{"title":"Zvanično pokretanje","body":"ProPeloton Manager je zvanično pokrenut."},
"pt":{"title":"Lançamento oficial","body":"ProPeloton Manager foi lançado oficialmente."}
}'::jsonb where update_number=0;
commit;
