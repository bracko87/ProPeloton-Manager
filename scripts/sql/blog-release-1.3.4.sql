-- Execute only after the frontend deployment has been verified and approved.
begin;
select public.ppm_blog_publish_release_v1(63,'Introducing the Blog','Game news, improvements and release notes are now available in the Blog. The Menu combines unread Inbox messages and Blog articles, while each keeps its own read status. Game versions now follow the published release ledger.');
update public.ppm_blog_entries set translations = '{
"de":{"title":"Der neue Blog","body":"Spielneuigkeiten und Updates erscheinen im Blog. Das Menü zeigt ungelesene Nachrichten und Blogartikel gemeinsam an. Die Versionsnummer folgt dem Veröffentlichungsverzeichnis."},
"fr":{"title":"Découvrez le Blog","body":"Les actualités et mises à jour sont disponibles dans le Blog. Le menu regroupe les messages et articles non lus. La version suit le registre des publications."},
"es":{"title":"Presentamos el Blog","body":"Las noticias y actualizaciones están disponibles en el Blog. El menú reúne los mensajes y artículos no leídos. La versión sigue el registro de publicaciones."},
"it":{"title":"Presentazione del Blog","body":"Notizie e aggiornamenti sono disponibili nel Blog. Il menu riunisce messaggi e articoli non letti. La versione segue il registro delle pubblicazioni."},
"ru":{"title":"Представляем блог","body":"Новости и обновления доступны в блоге. Меню объединяет непрочитанные сообщения и статьи. Версия определяется журналом выпусков."},
"hr":{"title":"Predstavljamo Blog","body":"Novosti i nadogradnje dostupne su na Blogu. Izbornik prikazuje nepročitane poruke i članke zajedno. Verzija prati evidenciju izdanja."},
"sr":{"title":"Predstavljamo Blog","body":"Novosti i nadogradnje dostupne su na Blogu. Meni prikazuje nepročitane poruke i članke zajedno. Verzija prati evidenciju izdanja."}
}'::jsonb where update_number=64;
commit;
