-- Retrospective daily summaries; version checkpoints reflect the owner-approved historical baseline, not verified deployment timestamps.
begin;
insert into public.ppm_blog_entries(update_number,published_at,title,body) values
(13, '2026-12-10 23:59:00+00', 'Launch-day improvements', 'Team restart and finance ledger fixes; equipment management, scouting, rider comparisons, sponsor panel and association guidance improvements.'),
(18, '2026-12-11 23:59:00+00', 'Team and equipment management', 'Improved equipment sales, maintenance and default setup; calendar race cards, rider profiles and voting access.'),
(27, '2026-12-12 23:59:00+00', 'Race preparation and community', 'Improved lineup management, stage profiles, race branding, contract balance and national association activation.'),
(33, '2026-12-13 23:59:00+00', 'Calendar and replay improvements', 'Improved calendar stage links, replay rider information, team highlighting, jersey presentation and voting.'),
(35, '2026-12-14 23:59:00+00', 'Fatigue and voting', 'Adjusted long-tour fatigue balance and improved voting reward feedback.'),
(40, '2026-12-15 23:59:00+00', 'Faster race preparation', 'Added Fast Purchase for missing race supplies and improved replay reliability and manual readability.'),
(47, '2026-12-16 23:59:00+00', 'Rankings and race organization', 'Improved team rankings, race timelines, naming rights, calendar focus and notification frequency.'),
(54, '2026-12-17 23:59:00+00', 'Transfers and competition rewards', 'Improved transfer filters, rider listings, training overview, prize information and international points for jersey podiums.'),
(56, '2026-12-18 23:59:00+00', 'Training and notifications', 'Improved regular training focus validation and removed recurring stage-planning daily reports.'),
(59, '2026-12-19 23:59:00+00', 'Race preparation interface', 'Improved registration timeline layout, rider previews and national association refresh.'),
(62, '2026-12-20 23:59:00+00', 'Race results and seasonal presentation', 'Separated cumulative race classifications from individual stage results and prepared seasonal presentation.'),
(63, '2026-12-21 23:59:00+00', 'Race preparation progress', 'Improved indicators distinguishing saved race plans from locked race plans.')
on conflict (update_number) do nothing;
commit;
