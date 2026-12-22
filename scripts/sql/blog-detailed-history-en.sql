begin;
update public.ppm_blog_entries set body = '- ProPeloton Manager officially launched on December 10, 2026.
- Create and manage a professional cycling team, recruit riders and organize staff.
- Prepare race lineups, equipment and supplies, and manage team finances.
- Follow race results, rankings and the international cycling calendar.' where update_number=0;
update public.ppm_blog_entries set body = '- Corrected team restart behavior so managers can restart their team with a more consistent starting state.
- Improved financial ledger handling to make team transactions easier to track.
- Refined equipment management and scouting workflows for everyday team administration.
- Improved rider comparison tools to support recruitment and lineup decisions.
- Updated sponsor panel presentation and guidance for national associations.' where update_number=13;
update public.ppm_blog_entries set body = '- Improved equipment sales and maintenance workflows to simplify management of existing inventory.
- Refined default equipment setup management for race preparation.
- Improved calendar race cards so managers can review upcoming competitions more easily.
- Updated rider profile presentation and improved access to voting.' where update_number=18;
update public.ppm_blog_entries set body = '- Refined lineup management to make race preparation easier to navigate.
- Improved stage profile presentation to help managers assess upcoming race terrain.
- Updated race branding and adjusted contract balance.
- Improved national association activation workflows.' where update_number=27;
update public.ppm_blog_entries set body = '- Improved calendar links to individual stages so managers can navigate directly to relevant race information.
- Refined rider information shown during race replays.
- Improved team highlighting to help managers follow their own riders.
- Updated jersey presentation and voting functionality.' where update_number=33;
update public.ppm_blog_entries set body = '- Adjusted fatigue balance for long stage races, where accumulated fatigue is especially important.
- The adjustment addresses the demands of multi-stage competition rather than changing completed results.
- Improved feedback for voting rewards so managers can better understand the outcome of voting.' where update_number=35;
update public.ppm_blog_entries set body = '- Introduced Fast Purchase for missing race supplies during race preparation.
- Managers can obtain required supplies without navigating away through the usual purchasing workflow.
- Improved race replay reliability.
- Improved game manual readability to make instructions easier to follow.' where update_number=40;
update public.ppm_blog_entries set body = '- Refined team ranking presentation and race timelines.
- Improved handling of sponsor naming rights so team identity is represented more consistently.
- Improved calendar focus to make relevant race information easier to find.
- Adjusted notification frequency to reduce repeated messages.' where update_number=47;
update public.ppm_blog_entries set body = '- Improved transfer filters and rider listings to support recruitment decisions.
- Refined the training overview to make rider development information easier to review.
- Improved presentation of competition prize information.
- Added international points for podium finishes in jersey classifications, recognizing achievements beyond the general classification.' where update_number=54;
update public.ppm_blog_entries set body = '- Improved validation of regular training focus selections.
- The change helps keep training selections consistent with the available training options.
- Removed recurring daily stage-planning reports to reduce unnecessary inbox messages.
- Managers can continue using the race preparation interface to review their plans.' where update_number=56;
update public.ppm_blog_entries set body = '- Improved registration timeline layout so preparation deadlines are easier to distinguish.
- Refined rider previews to support lineup selection during preparation.
- Improved refresh behavior for national association information.
- These changes focus on making existing management workflows clearer.' where update_number=59;
update public.ppm_blog_entries set body = '- Separated cumulative race classifications from individual stage results.
- Managers can distinguish overall standings from the outcome of a particular stage more easily.
- Improved the organization of race result information.
- Prepared seasonal visual presentation for the upcoming holiday period.' where update_number=62;
update public.ppm_blog_entries set body = '- Added a green Race plan saved indicator to identify saved preparation plans.
- Added a red Race plan locked indicator to distinguish plans that have passed their editing deadline.
- Managers can see preparation status directly in the race list.
- The indicators clarify whether a plan is saved or locked; they do not reopen locked preparation.' where update_number=63;
commit;
