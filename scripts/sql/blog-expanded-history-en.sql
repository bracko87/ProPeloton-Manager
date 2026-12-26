begin;
update public.ppm_blog_entries set body = '- Official launch of ProPeloton Manager.
- Managers can begin building and managing their cycling teams.
- The launch marks the starting point of the public release history.' where update_number = 0;
update public.ppm_blog_entries set body = '- Corrected team restart and financial ledger behavior.
- Improved equipment management and scouting workflows.
- Refined rider comparisons and sponsor panel presentation.
- Improved guidance for national associations.' where update_number = 13;
update public.ppm_blog_entries set body = '- Improved equipment sales and maintenance workflows.
- Refined default equipment setup management.
- Improved race cards in the calendar and rider profile presentation.
- Improved access to voting.' where update_number = 18;
update public.ppm_blog_entries set body = '- Improved race lineup management and stage profile presentation.
- Refined race branding.
- Adjusted contract balance.
- Improved national association activation.' where update_number = 27;
update public.ppm_blog_entries set body = '- Improved calendar links to individual stages.
- Refined rider information and team highlighting in race replays.
- Improved jersey presentation.
- Refined voting functionality.' where update_number = 33;
update public.ppm_blog_entries set body = '- Adjusted fatigue balance for long stage races.
- Improved feedback when voting rewards are received.' where update_number = 35;
update public.ppm_blog_entries set body = '- Added Fast Purchase to help managers obtain missing race supplies during preparation.
- Improved race replay reliability.
- Improved the readability of the game manual.' where update_number = 40;
update public.ppm_blog_entries set body = '- Improved team rankings and race timeline presentation.
- Refined sponsor naming rights handling.
- Improved calendar focus.
- Adjusted notification frequency to reduce repetition.' where update_number = 47;
update public.ppm_blog_entries set body = '- Improved transfer filters and rider listings.
- Refined the training overview.
- Improved prize information for competitions.
- Added international points for jersey classification podiums.' where update_number = 54;
update public.ppm_blog_entries set body = '- Improved validation of regular training focus selections.
- Removed recurring daily stage-planning reports to reduce unnecessary notifications.' where update_number = 56;
update public.ppm_blog_entries set body = '- Improved the layout of race registration deadlines.
- Refined rider previews during race preparation.
- Improved national association information refresh.' where update_number = 59;
update public.ppm_blog_entries set body = '- Separated cumulative race classifications from individual stage results.
- Prepared seasonal visual presentation.' where update_number = 62;
update public.ppm_blog_entries set body = '- Added clearer visual distinctions between saved and locked race plans.
- Managers can more easily identify whether a race plan has been saved or is locked against further editing.' where update_number = 63;
commit;
