import type { ManualSection } from './Manual'

export const revisedManualSections: ManualSection[] = [
  {
    "id": "quick-start",
    "category": "Getting Started",
    "title": "Your First Days as a Manager",
    "subtitle": "What to check before you enter your first race.",
    "overview": "You don't need to change everything as soon as you create a team. Your first job is to learn who you have, what you own and which races you can realistically enter.",
    "facts": [
      {
        "label": "Your daily starting point",
        "value": "Overview"
      },
      {
        "label": "Before spending",
        "value": "Finance and Equipment"
      }
    ],
    "details": [
      "Start on Overview. Look for urgent alerts, upcoming races and deadlines. If there are no urgent tasks, you can plan ahead instead of trying to do everything on your first visit.",
      "Open Squad and look at the riders you already have. Open individual Rider Profiles to find riders suited to flat roads, climbing, sprint finishes and time trials, and check wages and contracts. Form & Development shows fatigue and health. Premium managers can also compare the roster in Skills View and Financial View. Choose riders for the route, not simply by Overall.",
      "Open Training. Check the current plan before changing it. Riders who are racing soon may need lighter work or recovery; riders with time between races can work on their skills. The Head Coach can also manage a rolling training plan where delegation is available.",
      "Open Equipment and check Inventory and Race Supplies. Find out which items and consumables you already own before visiting Market. You do not need to replace a usable setup simply because a better one is for sale.",
      "Use Calendar to find a suitable race. Read the race profile, entry requirements and application deadline. After your team is accepted, open Race Preparation: select the riders and support resources in the Race Plan, then prepare the Stage Plans. Check the readiness status before the plans lock.",
      "Open Finance and compare your available cash with the expenses you expect before your next income. A team needs money for wages, race travel and supplies even when it makes no new purchases. What Should I Buy First? explains which investments can wait."
    ],
    "tips": [
      "For your first race, choose a route that suits several of your existing riders. You will learn more from that race than from buying a stronger rider without knowing what your team needs.",
      "After a race, check the results and your riders' fatigue before entering them again. Change your next plan if necessary.",
      "Use the clock in the footer to check deadlines. The dates on Calendar and Race Preparation are in-game dates."
    ],
    "relatedLinks": [
      {
        "label": "Open Overview",
        "to": "/dashboard/overview"
      },
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "What Should I Buy First?",
        "to": "/dashboard/manual?section=first-purchases"
      }
    ]
  },
  {
    "id": "first-purchases",
    "category": "Getting Started",
    "title": "What Should I Buy First?",
    "subtitle": "How to spend your starting budget without leaving the team short of money.",
    "overview": "You may already have the equipment, riders and supplies you need to start racing. Buy something because it solves a real problem, not because it is available or has a higher rating.",
    "details": [
      "Keep a cash reserve. On Finance, check the balance, expected income and upcoming expenses. Leave enough for rider and staff wages, race costs, replacement equipment and unexpected expenses. Do not count an unsigned sponsor deal or an expected prize as money you already have. If a purchase leaves you unable to cover your normal costs, postpone it.",
      "Race Supplies: check your stock before buying. Bidons / Water Bottles, Energy Gels and Nutrition Packs are consumed when used. A stage race needs supplies for several days, not just the first stage. Race Jersey Complete and Rain Jackets have limited uses rather than being consumed after a single stage. Buy for the number of riders and stages you expect to enter; use the Stage Plan requirements to decide how much you need.",
      "Equipment: open Inventory and look at the condition and suitability of your gear. A reliable existing setup can be enough for the races you have chosen. Replace missing or worn gear if it is needed, and compare the repair quote with the replacement price. Visit Market when you have identified a useful upgrade. Paying extra for a small improvement in a category you rarely use may not be worth it yet.",
      "Staff: start by looking at the jobs already covered. A Head Coach is useful for ongoing rider development; medical staff help with recovery and health, and a Mechanic supports equipment maintenance. A Sport Director supports race preparation. Consider which part of your team needs help most, then check salary and facility requirements before hiring. You do not have to fill every available position immediately.",
      "Scouting and transfers: look for a particular gap in your squad, such as a rider suited to mountains or time trials. Use Scouting to reduce uncertainty about an external rider before committing to an important deal. Compare a transfer fee, wages and contract length together. A free agent can still be expensive to employ. Avoid buying one expensive rider if the rest of the team cannot support that investment.",
      "Training: begin with Regular Training. Check whether the riders have a suitable plan and enough recovery time. Training Camps are a separate expense, so consider the timing, purpose, cost and riders' existing race commitments before booking. A camp is not automatically a better investment than a reliable everyday training plan.",
      "Infrastructure: facilities and assets are long-term investments. Upgrade when you need more staff capacity, better support or a particular asset for your race programme. Check the cost, construction time and any ongoing costs before confirming. Avoid building everything at once simply because higher levels are available.",
      "Other purchases: consider optional branding, premium services and other extras separately from essential team costs. Account Coins and club cash are different balances. Check which currency a purchase uses and what you receive before confirming it.",
      "For example, if you have a hilly stage race coming up and already own suitable equipment, it may be better to rest tired riders, replenish Race Supplies and keep the remaining money for wages than to buy an expensive flat-race upgrade. A different team with worn equipment may need to spend on replacements first."
    ],
    "tips": [
      "Use actual prices and available stock on the current game pages rather than a fixed shopping list. Different teams can make different sensible choices.",
      "Before a large purchase, ask yourself whether the team will benefit in the next few races, whether a cheaper option is sufficient, and whether you can still pay your bills."
    ],
    "relatedLinks": [
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Open Inventory",
        "to": "/dashboard/equipment?tab=inventory"
      },
      {
        "label": "Open Race Supplies",
        "to": "/dashboard/equipment?tab=race-supplies"
      },
      {
        "label": "Open Staff",
        "to": "/dashboard/staff"
      },
      {
        "label": "Open Scouting",
        "to": "/dashboard/scouting"
      },
      {
        "label": "Open Training",
        "to": "/dashboard/training"
      },
      {
        "label": "Open Infrastructure",
        "to": "/dashboard/infrastructure"
      }
    ]
  },
  {
    "id": "game-time",
    "category": "Getting Started",
    "title": "Game Time and Deadlines",
    "subtitle": "Work out how much real time you have before the next deadline.",
    "overview": "All teams share the same in-game calendar. The clock in the footer shows the current season, date and time. The game continues when you sign out, so a deadline can pass while you are away.",
    "facts": [
      {
        "label": "Normal game speed",
        "value": "1 in-game day = 12 real-life hours"
      },
      {
        "label": "1 in-game week",
        "value": "3½ real-life days"
      }
    ],
    "details": [
      "At the normal speed, two days pass in the game during one real day. The season number tells you which season the competition is in; January in the game does not have to be January in real life.",
      "Read the date and time on the actual deadline, not just the date of the race. For example, if it is 10 May at 08:00 in the game and your Race Plan closes on 11 May at 08:00, you normally have 12 real hours left. A deadline at 12:00 on the same game day would leave about two real hours.",
      "Calendar shows race dates and application information. Race Preparation tells you when the Race Plan and Stage Plans must be completed. These are separate steps. An accepted race can still have an unfinished preparation plan.",
      "Other systems use game time as well. A contract expiry, a training camp, a transfer offer or a scheduled payment may become due even if you have not logged in. Use the date shown for that action instead of counting days since your last visit.",
      "The game clock can be paused or its speed changed by the game administration. The examples above assume normal speed without interruptions. If the clock is unavailable or appears not to be updating, refresh and check the current status before relying on an estimated deadline."
    ],
    "tips": [
      "If you know you will be away overnight, finish plans that are due before your next visit. You can review or adjust them later if the editing window is still open."
    ],
    "relatedLinks": [
      {
        "label": "Open Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Open Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Race Plan guide",
        "to": "/dashboard/manual?section=race-plan-deep"
      },
      {
        "label": "Stage Plan guide",
        "to": "/dashboard/manual?section=stage-plan-deep"
      }
    ]
  },
  {
    "id": "coins",
    "category": "Coins and Account",
    "title": "Coins — Account Wallet, Rewards and Optional Services",
    "subtitle": "Keep account currency separate from the club's operating cash.",
    "overview": "Coins belong to the user account. Club cash pays wages, transfers, equipment and infrastructure. The current Premium & Billing page describes core gameplay as free; Coins and Premium are optional services, not a requirement to buy ordinary race results.",
    "facts": [
      {
        "label": "Welcome offer",
        "value": "20 Coins and a seven-real-day welcome Premium trial for eligible new registered accounts, as displayed"
      },
      {
        "label": "Referral rewards",
        "value": "2 Coins after 3 distinct real activity days; 40 Coins for the first qualifying paid conversion"
      },
      {
        "label": "Voting challenge",
        "value": "10 Coins over a completed 7-day cycle; 45 total Coins and limited Premium for 30 consecutive completed days"
      }
    ],
    "details": [
      "Check the account Coin balance in the dashboard and Premium & Billing. Use Finance for the separate club cash balance. A club cash shortage cannot be covered simply by reading a positive Coin balance.",
      "The game presents ordinary club management, racing, training, transfers, finance, equipment and infrastructure as core free gameplay. Older daily charge terminology can appear in historical Coin transaction labels; do not assume a recurring gameplay fee from those labels. Check the current account and service terms.",
      "Coins can be used for optional services such as additional scouting, shortlist entries, replay access where a charge applies, permanent capacity unlocks, Association contributions and paid-Premium development programmes. Review the specific price and eligibility before confirming; some optional services require paid Premium in addition to Coins.",
      "Coin Packages lists the available purchases and their real-money prices. Compare actual package size and price per Coin rather than assuming a larger package is needed. You can play the core game without buying a package.",
      "Open the Coin transaction history to review purchases, grants, rewards and spending. Use the actual credited balance rather than an estimated reward or a checkout success screen. The current history displays up to twenty transactions per page.",
      "Eligible registered accounts can earn rewards through referrals, supported earn-Coin services and the Community Voting Challenge. These are optional. A guest test account does not qualify for the authenticated voting reward flow.",
      "A permanent Coin unlock and temporary access through Premium are not the same. Read the offer before spending; a trial or limited reward entitlement does not automatically waive a permanent unlock charge or satisfy a paid-Premium requirement.",
      "Coins are account-level assets rather than club income. Liquidation or a team restart is not the same as closing the user account. Review destructive account/team actions separately before confirming."
    ],
    "tips": [
      "Check the ledger before reporting a missing reward; never purchase again solely because a payment confirmation is still processing.",
      "Spend Coins on features you actually intend to use."
    ],
    "relatedLinks": [
      {
        "label": "Open Premium & Billing",
        "to": "/dashboard/pro-packages"
      },
      {
        "label": "Open Invite Friends",
        "to": "/dashboard/invite-friends"
      },
      {
        "label": "Premium and subscriptions",
        "to": "/dashboard/manual?section=pro-packages-deep"
      },
      {
        "label": "Guest access",
        "to": "/dashboard/manual?section=public-home-beta"
      },
      {
        "label": "Club finances",
        "to": "/dashboard/manual?section=finance"
      }
    ]
  },
  {
    id: 'club-identity',
    category: 'Club Identity',
    title: 'Club Branding, Logo and Jersey',
    subtitle: 'Team name, colors, logo, jersey and sponsor naming-rights locks.',
    overview:
      'Your club identity includes name, colors, logo and jersey. It is managed through Customize Team, but sponsor naming-rights deals can temporarily lock or change parts of the public display.',
    facts: [
      { label: 'Logo formats', value: 'JPG, PNG, WEBP' },
      { label: 'Logo max size', value: '0.5 MB' },
      { label: 'Jersey formats', value: 'JPG, PNG, WEBP' },
      { label: 'Jersey max size', value: '1 MB and 512 × 512 px or smaller' },
      { label: 'Logo storage', value: 'Uploaded logos are converted to PNG' },
    ],
    details: [
      'Save your changes in Customize Team. A sponsor naming-rights agreement can restrict edits to the club name or change the name displayed during the season.',
      'Choose a supported image format and keep the file within the size limit. The game converts uploaded logos to PNG.',
      'Removing a logo restores a generated base logo instead of leaving the club without a logo. The base logo uses the team colors.',
      'Choose a home jersey from the available designs, or use an image URL or upload when the selected option supports it. A default jersey is available if you have no custom kit.',
      'A naming-rights sponsor usually pays more, but temporarily changes the displayed team name during the season. The original name returns at the beginning of the next season.',
    ],
    tips: ['Use clear logos that still work at small sizes.', 'Do not accept naming rights only for money; understand the identity effect.'],
    relatedLinks: [{ label: 'Customize Team', to: '/dashboard/customize-team' }],
  },
  {
    "id": "overview",
    "category": "Dashboard",
    "title": "Overview — Your Daily Routine",
    "subtitle": "What to check first when you log in.",
    "overview": "Overview is the place to see what has changed at your club since your last visit. You do not need to visit every menu every day. Start with the items that need your attention, then work on your longer-term plans.",
    "details": [
      "Read Club Status & Team Copilot. The Team Copilot shows core reminders, such as a rider who is unwell, an expiring contract, a race or equipment issue, or low morale. Open the related page to see the full information. An all-clear message means no current reminder was found, not that every future race plan is complete.",
      "Check Upcoming Schedule for your next commitment, then open Race Preparation to deal with anything that needs a lineup or Stage Plan. The race information guide explains the difference between Upcoming Schedule and Next Team Race.",
      "Check unread Notifications and Inbox messages. Notifications include game events and warnings, while Inbox is where you read conversations. Deal with deadlines and rider availability before optional purchases.",
      "Review Last Team Race before planning your next lineup. If the same riders are racing again soon, use Squad and Training to decide whether to rest them or change the selection.",
      "Check your finances before committing to a new expense. Finance Health shows how your operating income compares with expenses, not just how much money is in the account. Open Finance if the balance is falling or a large payment is approaching.",
      "Finally, review any ongoing work under Active Operations. For example, if you are waiting for an item to be repaired or a club activity to finish, check the relevant page rather than starting the same work again."
    ],
    "tips": [
      "Example: if a Stage Plan is due tonight and a rider is tired, finish the lineup decision first. A transfer that has no immediate deadline can wait."
    ],
    "relatedLinks": [
      {
        "label": "Open Overview",
        "to": "/dashboard/overview"
      },
      {
        "label": "Open Notifications",
        "to": "/dashboard/notifications"
      },
      {
        "label": "Open Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Overview panels and Staff Advisory",
        "to": "/dashboard/manual?section=overview-deep"
      },
      {
        "label": "Race information on Overview",
        "to": "/dashboard/manual?section=overview-race-world"
      }
    ]
  },
  {
    "id": "notifications-inbox",
    "category": "Dashboard",
    "title": "Notifications and Inbox — What Needs Your Attention?",
    "subtitle": "Distinguish game alerts, management decisions and conversations.",
    "overview": "Notifications explain events and changes in the game. Inbox contains conversations with other managers or administrators, including bug-resolution feedback. Read both regularly, particularly before race and contract deadlines.",
    "facts": [
      {
        "label": "Notifications",
        "value": "Unread and Read; search, category filters and action links"
      },
      {
        "label": "Inbox",
        "value": "Direct and administrator conversations; unread counts and reply permissions"
      },
      {
        "label": "Bug feedback",
        "value": "Issue fixed or Issue still exists, when a resolution message requests feedback"
      }
    ],
    "details": [
      "Start with unread Notifications. Open a relevant item to read the full details and follow its action link when there is a decision or task to complete. Opening or marking an alert read does not itself submit a race plan, accept a contract or pay a debt.",
      "Prioritize approaching deadlines, incomplete preparation, health and financial warnings, national duty and contract decisions. Use the in-game date and clock for game deadlines; real-world subscriptions and account-expiry notices use their own dates.",
      "Use search or category filters to locate an older alert. Read notifications can still contain useful links or details. Preferences can change which optional groups are displayed, but hiding a reminder does not remove the underlying obligation.",
      "Open Inbox to check conversations and administrator messages. Opening a conversation marks it read; where replies are enabled, write your response in the existing thread.",
      "If an administrator sends a bug-resolution message, test the affected feature before using Issue fixed or Issue still exists. The latter requires a description and reopens the existing report. Ordinary reading of the message is not a confirmation that the bug has been fixed.",
      "Use the page-specific Bug Report action for reproducible technical issues, Contact Us for general private support, and the community channel for public discussions. Keep login credentials and payment details private."
    ],
    "tips": [
      "Check both Notifications and Inbox when returning to the game.",
      "Follow the action link and verify the resulting status on the actual management page."
    ],
    "relatedLinks": [
      {
        "label": "Open Notifications",
        "to": "/dashboard/notifications"
      },
      {
        "label": "Open Inbox",
        "to": "/dashboard/inbox"
      },
      {
        "label": "Open Preferences",
        "to": "/dashboard/preferences"
      },
      {
        "label": "Notification Center",
        "to": "/dashboard/manual?section=notification-center-deep"
      },
      {
        "label": "Important alerts",
        "to": "/dashboard/manual?section=notification-examples"
      },
      {
        "label": "Inbox feedback",
        "to": "/dashboard/manual?section=inbox-deep"
      },
      {
        "label": "Support and bug reports",
        "to": "/dashboard/manual?section=contact-forum-support"
      }
    ]
  },
  {
    "id": "squad-riders",
    "category": "Riders",
    "title": "Squad — Getting to Know Your Riders",
    "subtitle": "Use the roster views to understand your team before making changes.",
    "overview": "Squad is where you manage the riders who belong to your club. Start with First Squad, which is your senior racing roster. You do not need to recruit new riders until you know the strengths and weaknesses of the ones you already have.",
    "facts": [
      {
        "label": "First Squad capacity",
        "value": "18 riders"
      },
      {
        "label": "Free roster views",
        "value": "General View, Form & Development"
      },
      {
        "label": "Premium roster views",
        "value": "Financial View, Skills View"
      }
    ],
    "details": [
      "General View shows each rider's name, country, Role, Activity, Age, Overall and Status. It is a useful starting point when you want to find someone for an upcoming race. Select a rider's name to open the full profile.",
      "Activity tells you what the rider is currently doing. Race and Training camp indicate an ongoing commitment; Free means no current race or camp is shown. It does not automatically mean the rider is healthy or eligible for another event. Check Status and any selection restrictions too.",
      "Form & Development brings Potential, Morale, Fatigue and Health together. Use it before selecting riders or changing training. If several riders are tired, you may need to rotate the squad rather than entering the same group in another race.",
      "Financial View shows Value, Wage and Contract Expires for the whole roster. This Premium view is useful when comparing the cost of keeping several riders. Individual contract information is still available in the owned Rider Profile. Market Value is an estimate, not the amount you are guaranteed to receive in a sale.",
      "Skills View is a Premium roster comparison with six attributes: SP (Sprint), CL (Climbing), TT (Time Trial), FL (Flat), EN (Endurance) and RC (Recovery). Open a rider's profile for all nine attributes, including Resistance, Race IQ and Teamwork. You can inspect your own riders individually without buying access to this roster view.",
      "The other squad panels can show health concerns, results, recent races and the next race selection. Some consolidated reports require Premium. If a team-wide panel is locked, use the individual rider profiles and the normal warnings to make your decisions."
    ],
    "tips": [
      "Before making your first transfer, identify two or three riders who suit your upcoming races and any real gaps in the roster. A full roster is not necessarily a balanced roster."
    ],
    "relatedLinks": [
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Rider attributes",
        "to": "/dashboard/manual?section=rider-skills-deep"
      },
      {
        "label": "Rider Profile",
        "to": "/dashboard/manual?section=rider-profile-deep"
      }
    ]
  },
  {
    "id": "rider-profile-skills",
    "category": "Riders",
    "title": "Overall, Condition and Race Selection",
    "subtitle": "Why a rider's current condition can matter as much as their skill ratings.",
    "overview": "Overall (OVR) gives a quick summary of a rider's ability. It helps when browsing a roster, but it does not tell you how well the rider will handle a particular race today.",
    "details": [
      "Distinguish ability from condition. The nine attributes describe what a rider is capable of. Fatigue, Morale, availability and Race Sharpness describe the rider's present situation. A rider can have excellent attributes but arrive at a race in poor condition.",
      "Fatigue measures accumulated tiredness. The visible labels are Fresh, Normal, Tired, Very Tired and Exhausted. A higher fatigue score means more tiredness, not greater fitness. A rider who is Fit can still be exhausted. High fatigue alone is a selection warning rather than an automatic medical ban.",
      "Availability describes health and eligibility. Fit means no current health restriction of that type. Not fully fit means the rider has not completely recovered and may still be selectable. Injured or Sick riders can be unavailable. Check the actual Selection information in the profile and Race Preparation before confirming your lineup.",
      "Morale describes the rider's current morale, shown from Bad through Low, Okay, Good and Great. If morale is poor, review the rider's recent situation and avoid assuming that another difficult race or more training will fix it.",
      "Race Sharpness is the rider's racing rhythm, not the same as fatigue or skill. A fresh rider who has not raced for a while may lack sharpness. A rider with good sharpness may nevertheless need rest. The detailed Race Sharpness guide explains this balance.",
      "Potential describes development prospects, not today's race ability. Read Rider Development, Age and Potential for the meaning of the Potential labels and how skills improve.",
      "Example: two climbers have similar Climbing and Endurance. One is Fresh and Fit, while the other is Very Tired after several races. If both are eligible, the fresher rider may be the better choice for a new mountain stage. The more tired rider is not necessarily a worse long-term investment."
    ],
    "relatedLinks": [
      {
        "label": "Fitness, fatigue and health",
        "to": "/dashboard/manual?section=fitness-health-deep"
      },
      {
        "label": "Race Sharpness",
        "to": "/dashboard/manual?section=race-sharpness-deep"
      },
      {
        "label": "The nine attributes",
        "to": "/dashboard/manual?section=rider-skills-deep"
      },
      {
        "label": "Open Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Rider Development, Age and Potential",
        "to": "/dashboard/manual?section=rider-development-potential"
      }
    ]
  },
  {
    "id": "rider-development-potential",
    "category": "Riders",
    "title": "Rider Development, Age and Potential",
    "subtitle": "How riders improve over time, why progress can be slow and what changes as they get older.",
    "overview": "A rider does not become stronger simply because you sign them or select Hard training. Development comes from useful activity over time. Regular Training, Training Camps and racing can all contribute, while age, inactivity, health and the type of work influence the outcome.",
    "details": [
      "Start with a purpose for the rider. If a young rider already has good Climbing and Endurance, you might develop them for mountain stages. A rider with good Flat and Teamwork could become a useful helper. You can work on weaknesses too, but you do not need to turn every rider into an all-rounder.",
      "Training produces small amounts of progress in individual attributes. A training focus usually favours certain skills while also working on related areas. Sprint training, for example, mainly helps sprinting, with some benefit to other skills. Repeatedly concentrating on one specialty can also contribute to small losses in neglected areas. Use a varied programme when you want to maintain a broader range of abilities.",
      "Progress is accumulated rather than added as a whole skill point after every session. During the normal weekly development processing, which takes place on in-game Monday, earned changes are converted into visible attribute values when enough progress has accumulated. Smaller amounts carry forward. If Climbing is still 62 after several sessions, that does not necessarily mean the sessions produced nothing.",
      "Racing also contributes to development. Completing races gives riders experience in areas such as Endurance, Resistance, Race IQ and Teamwork. The race profile and duties can influence additional progress: mountain racing offers climbing experience, time trials offer time-trial experience, and support duties can develop teamwork. A race result is not the only measure of what a rider learned. Racing too often, however, can leave the rider tired for the next event.",
      "Potential describes a rider's development prospects. The labels are Limited, Average, Promising, High and Elite. A rider with higher Potential generally has a better opportunity to develop, especially while young, but Potential is not the same as Overall or a guaranteed future rating. Two riders with the same label can develop at different speeds.",
      "Age matters. Younger riders generally benefit more from development and have longer to improve before age-related losses become important. Riders in their twenties can combine development with competitive results. As riders move into their later twenties and thirties, improvement generally becomes slower and age-related physical decline can gradually offset training gains. A rider does not automatically become unsuitable for racing on a particular birthday.",
      "Older riders can remain valuable. An experienced specialist with strong current attributes may be the best choice for important races now, even when a younger rider has better development prospects. Consider the older rider's current ability, condition, wage and planned role rather than age alone. Continued suitable training and racing can help maintain useful skills.",
      "Long periods without meaningful training or racing can lead to gradual skill losses. A short planned rest is different from abandoning a rider's development programme. Extended injury or illness can also interrupt progress; allow the rider to recover rather than forcing hard training to make up for missed work.",
      "Developing Team and Youth Academy are separate routes for building younger riders over time. They have their own eligibility, management and access rules. If you have those programmes available, read their guides before moving a rider or recruiting a prospect. The aim is to give riders a suitable workload and opportunities, not merely to move them into another roster."
    ],
    "tips": [
      "Think in in-game weeks and months rather than individual sessions. Review actual changes and condition together before increasing workload.",
      "Example: a young climber with High Potential may be a good long-term signing, but an experienced climber who is already strong and fresh may still be your better leader for next week's tour. You can develop the younger rider without expecting them to win immediately."
    ],
    "relatedLinks": [
      {
        "label": "Regular Training",
        "to": "/dashboard/manual?section=regular-training-deep"
      },
      {
        "label": "Training Camps",
        "to": "/dashboard/manual?section=training-camps-deep"
      },
      {
        "label": "Developing Team",
        "to": "/dashboard/manual?section=developing-team"
      },
      {
        "label": "Youth Academy",
        "to": "/dashboard/manual?section=youth-academy"
      },
      {
        "label": "Following rider progress",
        "to": "/dashboard/manual?section=rider-development-monitoring"
      }
    ]
  },
  {
    "id": "rider-development-monitoring",
    "category": "Riders",
    "title": "Following Rider Progress",
    "subtitle": "Understand visible skill changes, recorded history and pending progress.",
    "overview": "You can follow the progress of a rider by comparing their actual attributes over time. Do not judge a development plan by a single race result, by Overall alone or by the expectation that every training session must produce a visible increase.",
    "details": [
      "Open an owned Rider Profile and look at Skill Attributes. When a recent change is available, a small positive or negative indicator can appear beside an attribute. This tells you what changed; the associated source information, where shown, helps explain whether training, racing, age or inactivity contributed.",
      "Overall can stay the same even when one or more attributes change. For example, an increase from 62 to 63 in Climbing can be useful to a mountain rider even if the displayed Overall has not moved. Look at the skills that matter for the rider's intended role.",
      "The Performance tab on the owned Rider Profile provides Premium analysis, including Skill progression over the last 26 or 52 in-game weeks where records exist. Use the longer view to distinguish a short plateau from a more persistent trend. The ordinary current skill values are still available without Premium.",
      "Rider Development Lab is available through the development area in Training and Premium Center. It compares recorded skill changes across the latest eight in-game weeks. The figure is the combined net change across the nine attributes, not the change in Overall. A gain in one skill and a loss in another can offset one another.",
      "Pending skill progress is earned progress that has not yet been converted into permanent attribute changes. It is not a forecast of the rider's eventual Potential and it should not be added directly to their visible ratings. Several small gains can be spread across different attributes; a positive pending total does not guarantee a particular attribute increase at the next update.",
      "History coverage tells you how much recorded development information is available. If there are not enough comparable weekly records, the game cannot show a meaningful trend. No recorded change is different from no recorded history. Allow the game to collect real weekly records before drawing conclusions.",
      "Development leaders, Prospect watch and Fatigue watch can help you decide which riders to inspect. A rider appearing in Prospect watch is worth reviewing, not automatically worth selecting or promoting. If a developing rider repeatedly appears in Fatigue watch, review their workload before adding more sessions. These tools provide information; they do not increase skills by themselves.",
      "Example: a rider shows no visible change this week, but their pending progress has increased. If the training plan suits their role and they remain in good condition, there is no need to switch to Hard simply to make the numbers move faster. Check again after further weekly processing."
    ],
    "tips": [
      "Compare similar periods with enough history. A rider returning from injury may need time to rebuild before a development trend becomes clear."
    ],
    "relatedLinks": [
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Open Rider Development Lab",
        "to": "/dashboard/training?tab=development"
      },
      {
        "label": "Open Premium Center",
        "to": "/dashboard/premium-center?tab=development"
      },
      {
        "label": "Rider Development, Age and Potential",
        "to": "/dashboard/manual?section=rider-development-potential"
      },
      {
        "label": "Regular Training",
        "to": "/dashboard/manual?section=regular-training-deep"
      }
    ]
  },
  {
    "id": "developing-team",
    "category": "Riders",
    "title": "Developing Team (U23) — Getting Started",
    "subtitle": "Decide when to open a second squad and how to keep it operating.",
    "overview": "The Developing Team is a second racing squad connected to your main club. It gives younger riders opportunities to train and compete while you continue to manage the First Squad. It is an optional paid Premium service, with a separate seasonal coin cost.",
    "facts": [
      {
        "label": "First activation",
        "value": "After 60 in-game days, with paid Premium and 50 coins"
      },
      {
        "label": "Seasonal renewal",
        "value": "50 coins, with paid Premium"
      },
      {
        "label": "Roster capacity",
        "value": "10 riders"
      },
      {
        "label": "Entry age",
        "value": "23 or younger"
      },
      {
        "label": "Highest competition level",
        "value": "Continental"
      }
    ],
    "details": [
      "Start in Preferences and find Developing Team. The service becomes available once the club has completed 60 in-game days. Having a paid Premium subscription and enough coins is also required. A free trial alone does not satisfy the paid Premium requirement. Waiting longer in real life does not replace the in-game day requirement.",
      "First activation costs 50 coins. The new team is named after your main club with U23 added to its name. After activation, open Squad and select Developing Team to see the roster, current competition and movement-window information.",
      "The Developing Team is not a storage area for unlimited spare riders. You have ten roster places. The First Squad has eighteen. Choose younger riders who still need development and meaningful racing opportunities instead of moving everyone who is temporarily out of your senior lineup.",
      "Plan the financial commitment before activating. The seasonal coin fee is separate from the club's ordinary cash expenses. Riders have contracts and wages, and racing, staff and training can create additional costs. Review Finance and rider contracts before expanding the club structure.",
      "Developing Team riders can participate in their own races when eligible and when the team has the required access. The team cannot advance above Continental level. It is intended as a development pathway, not a way to create a second top-tier senior squad.",
      "Activation does not guarantee faster development for every rider. Their age, Potential, training, race activity, fatigue and staff support still matter. Give riders suitable opportunities and enough recovery rather than judging the service only by race wins.",
      "Seasonal access is separate from your Premium subscription. Review the current season, access end, next renewal and Automatically renew each season setting in Preferences. Renewal costs 50 coins and requires paid Premium. Keep enough coins and check your subscription before the season changes.",
      "If paid Premium expires during an already purchased season, ordinary U23 management becomes read-only. Eligible riders may finish already-scheduled races and can still move between squads during normal movement windows until the paid season ends. New race preparation and ordinary management are restricted.",
      "Do not assume that an unpaid renewal simply freezes your roster for later use. At season rollover, an unrenewed Developing Team closes and its remaining riders become Free Agents. Reactivating the service does not automatically restore those riders. Review the roster and available movement windows before deciding not to renew."
    ],
    "tips": [
      "Activate only if you can support the squad for the season and have a plan for moving its riders into the First Squad.",
      "Keep renewal coins separate from coins you intend to spend on other optional services."
    ],
    "relatedLinks": [
      {
        "label": "Open Preferences",
        "to": "/dashboard/preferences"
      },
      {
        "label": "Open Developing Team",
        "to": "/dashboard/developing-team"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Rider development",
        "to": "/dashboard/manual?section=rider-development-potential"
      },
      {
        "label": "Developing Team roster and movement",
        "to": "/dashboard/manual?section=developing-team-deep"
      }
    ]
  },
  {
    "id": "staff",
    "category": "Riders",
    "title": "Staff — Building Your Support Team",
    "subtitle": "Choose employees according to the work your club needs.",
    "overview": "Staff salaries are recurring commitments. Start with the positions that solve your current problems rather than filling every available slot.",
    "details": [
      "Open Staff to review employees, their role, attributes, current assignments, contracts and available capacity. Use the Staff Market to recruit and Finance to check whether the club can sustain the additional wages.",
      "A Head Coach is a useful first priority for a development-focused squad. A Team Doctor or Physio is worth considering when health and recovery are a recurring problem. A Mechanic helps protect equipment; a Sport Director is useful when race preparation becomes a priority.",
      "Choose a Scout / Analyst when recruitment information is a genuine need. An additional Trainer is more useful when you already have a coaching structure and enough budget to support it.",
      "Do not confuse ordinary employment with paid advisory reports. An employee's normal contribution does not require purchasing Staff Briefing Centre access.",
      "Check availability before counting on an employee for a race or camp. Courses and overlapping assignments can reduce or suspend their contribution.",
      "The Head Coach can optionally manage a rolling Today, Tomorrow and Day +2 training plan. Trainers support the plan but do not own this automation.",
      "The U23 Head Coach can manage developing-team training and generate stage tactics when the relevant automation is enabled. Academy delegation is separate; see the Youth Academy guide."
    ],
    "relatedLinks": [
      {
        "label": "Staff Market",
        "to": "/dashboard/transfers?tab=staff"
      },
      {
        "label": "Infrastructure",
        "to": "/dashboard/infrastructure"
      }
    ]
  },
  {
    "id": "training",
    "category": "Training",
    "title": "Training — Planning the Rider's Workload",
    "subtitle": "Choose useful training, allow recovery and prepare riders for the races that matter.",
    "overview": "Training is a long-term investment in your riders. The aim is to improve their skills without leaving them too tired to race. Start with the race calendar, then decide what each rider needs between events.",
    "details": [
      "Regular Training is for everyday sessions when riders are free. Use Team Defaults for the usual plan and Rider Overrides when an individual rider needs something different. The Regular Training guide explains how to save and change these plans.",
      "Training Camps are separately booked blocks of focused work. They involve travel, accommodation and other expenses, so choose a camp only when it fits your calendar and budget. A camp is not required for normal rider development.",
      "The development area in Training provides Premium analysis of recorded progress. It does not replace the ordinary training controls, which are available to free managers.",
      "Before increasing intensity, look at the rider's upcoming races, current fatigue, health and intended role. A rider preparing for an important event tomorrow may benefit more from rest than from another skill-building session.",
      "Useful sessions contribute to gradual skill development; racing adds experience but also workload. Daily fatigue and longer-term attribute progression are separate processes. Check the rider again after the game has processed the activity rather than expecting immediate permanent gains."
    ],
    "tips": [
      "Start with a manageable Team Default. Adjust riders individually when their health, race schedule or development needs differ."
    ],
    "relatedLinks": [
      {
        "label": "Open Training",
        "to": "/dashboard/training"
      },
      {
        "label": "Regular Training",
        "to": "/dashboard/manual?section=regular-training-deep"
      },
      {
        "label": "Training focus and intensity",
        "to": "/dashboard/manual?section=training-focus-intensity"
      },
      {
        "label": "Training Camps",
        "to": "/dashboard/manual?section=training-camps-deep"
      },
      {
        "label": "Rider development",
        "to": "/dashboard/manual?section=rider-development-potential"
      },
      {
        "label": "Fatigue and health",
        "to": "/dashboard/manual?section=fitness-health-deep"
      }
    ]
  },
  {
    "id": "equipment",
    "category": "Equipment",
    "title": "Equipment, Setups, Inventory and Market",
    "subtitle": "Find what your club already owns before buying new gear.",
    "overview": "Equipment is a shared club resource. Use Overview to build a suitable setup, Inventory to manage the individual items you own, Market to buy gear and Race Supplies to replenish stock.",
    "facts": [
      {
        "label": "Six equipment categories",
        "value": "Frame, wheelset, tires, groupset, helmet, shoes"
      },
      {
        "label": "Main tabs",
        "value": "Overview, Inventory, Market, Race Supplies"
      },
      {
        "label": "Quality labels",
        "value": "Basic, Good, Super"
      }
    ],
    "details": [
      "Start with Overview. Check your default setup, saved presets, category readiness and available quantities. A setup describes the equipment models to use; owning one example of a model does not equip every rider.",
      "Open Inventory before Market. Check the condition and availability of your existing gear. Equipment with usable condition that fits your next race can be a better investment than a new, expensive model.",
      "Market lets you filter and compare items by category, terrain role, quality, bonuses and price. Select the model and quantity you need, check the final purchase quote and available club cash, then confirm. Purchase only enough to solve the identified shortage or performance need.",
      "When planning a climbing race, compare mountain and fatigue-reduction bonuses. For a flat sprint stage, check flat and sprint bonuses. For a time trial, compare time-trial bonuses rather than assuming the most expensive road frame is the best choice.",
      "The First Squad and Developing Team share the main club's physical inventory and race supplies, even though their sporting presets can differ. Check the other team's commitments when both squads race. Creating a Developing Team does not create a second independent stockroom.",
      "Check the Stage Plan's equipment assignments and capacity warnings. Buying equipment alone does not choose it for your riders; select a suitable preset before the deadline."
    ],
    "tips": [
      "Buy equipment for the races you actually enter, not for every possible terrain at once.",
      "Keep club cash for supplies, race costs and wages."
    ],
    "relatedLinks": [
      {
        "label": "Open Equipment",
        "to": "/dashboard/equipment"
      },
      {
        "label": "Equipment categories",
        "to": "/dashboard/manual?section=equipment-category-deep"
      },
      {
        "label": "Setup capacity and bonuses",
        "to": "/dashboard/manual?section=equipment-caps-deep"
      },
      {
        "label": "Inventory and repair",
        "to": "/dashboard/manual?section=equipment-inventory-deep"
      }
    ]
  },
  {
    "id": "race-supplies",
    "category": "Equipment",
    "title": "Race Supplies",
    "subtitle": "Keep riders supplied without overbuying.",
    "overview": "Consumables are used up when allocated and used in a race. Jerseys and rain jackets are reusable until their remaining stage uses are exhausted. Check the needs of each stage rather than assuming the whole tour requires the same quantities.",
    "facts": [
      {
        "label": "Consumables",
        "value": "Bidons / Water Bottles, Energy Gels, Nutrition Packs"
      },
      {
        "label": "Reusable equipment",
        "value": "Race Jersey Complete (10 stage uses), Rain Jackets (25 stage uses)"
      },
      {
        "label": "Fast Purchase",
        "value": "Replenishes missing stock for the current editable Stage Plan"
      }
    ],
    "details": [
      "Open Equipment > Race Supplies to check available stock and purchase quantities. For reusable items, check both usable units and remaining stage uses; ten jackets with one use left each are not equivalent to ten new jackets.",
      "For normal road stages the team-wide allocation is 1–10 bidons, 0–4 gels and 0–2 nutrition packs per rider. Defaults are 2, 2 and 1 respectively. The separate Power Gel live-energy preview caps at two effective gels; the third and fourth gels can still contribute ordinary supply effects. See the detailed guide before deciding how much to buy.",
      "Race Jersey Complete is strongly recommended. A shortage does not exclude riders from the race; they ride in normal team clothing and the team receives a proportional preparation penalty. The stage planner automatically selects rain jackets for all riders in qualifying rain or cold weather (below 15°C); a jacket shortage does not prevent participation.",
      "When Stage stock check reports a shortage, use Fast Purchase directly on the Stage Planning page. It buys only the missing quantities, using the existing club purchase system and club cash, then refreshes available stock and the effects preview without changing or saving your plan.",
      "For example, if the current plan requires 48 bidons and only 12 are available for the stage, Fast Purchase buys 36 if the shortage is unchanged. If another purchase has already replenished some of the shortage, the feature reduces the order rather than buying duplicates.",
      "After buying, check the refreshed availability, then save the Stage Plan separately when you are satisfied with its riders, tactics, equipment and supplies. A successful purchase is not a submitted Stage Plan."
    ],
    "tips": [
      "Plan supplies across all upcoming stages and both squads.",
      "Use Fast Purchase for a specific shortage; use Race Supplies when you deliberately want to build a reserve."
    ],
    "relatedLinks": [
      {
        "label": "Open Race Supplies",
        "to": "/dashboard/equipment?tab=race-supplies"
      },
      {
        "label": "Race supplies and Fast Purchase guide",
        "to": "/dashboard/manual?section=race-supplies-deep"
      },
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      }
    ]
  },
  {
    "id": "infrastructure",
    "category": "Infrastructure",
    "title": "Infrastructure — Facilities, Assets and Long-Term Investment",
    "subtitle": "Build for actual sporting needs and budget for recurring maintenance.",
    "overview": "Infrastructure has two distinct parts: ten facility types that provide long-term club benefits, and five types of race-support assets that can be delivered, assigned, repaired and sold. Neither is an instant solution to a race deadline.",
    "facts": [
      {
        "label": "Six core facilities",
        "value": "Club House, Training Center, Medical Center, Youth Academy, Mechanics Workshop, Scouting Office"
      },
      {
        "label": "Four specialist facilities",
        "value": "Team Residential Campus, Sprint Performance Circuit, Climbing Performance Center, Team Time Trial Center"
      },
      {
        "label": "Five asset types",
        "value": "Team Cars, Team Bus, Equipment Van, Mobile Workshop, Medical Van"
      }
    ],
    "details": [
      "Open Infrastructure > Facilities and examine your existing levels. Open the details of a building to compare the current and next levels, staff unlocks, effects, construction price, duration and monthly upkeep. Do not rely solely on its short description.",
      "Choose the upgrade that addresses an actual bottleneck. A Training Center can support regular development, a Medical Center improves health support, and a Scouting Office can raise report quality and scout capacity. Staff roles may still have separate access and squad eligibility requirements.",
      "The Club House supports administration and displays payroll, operating-cost and tax-rebate benefits at relevant levels. The Mechanics Workshop supports technical capacity and equipment maintenance. The Youth Academy facility improves youth development; it is not the same as activating the separate U16 academy.",
      "The four single-level specialist facilities have prerequisites and substantial construction and upkeep costs. Sprint, climbing and time-trial centers target their own development focuses; the residential campus provides home-base accommodation support. See the facility guide for the configured values.",
      "Facilities are paid for when a construction job starts, with benefits becoming available after completion. Check the in-game completion date, job capacity and ongoing maintenance before confirming.",
      "Open Assets to review the garage by vehicle type. An asset order uses a garage slot while delivery is pending. Compare the support effects, price and delivery date before buying; an ordered vehicle cannot support a race until it arrives.",
      "Select available assets in Race Preparation when they suit the event. Check assignment locks and condition before planning maintenance or a sale. Keep funds for wages, tax, supplies and the upkeep of facilities already built."
    ],
    "tips": [
      "Start with a useful upgrade, not the most expensive building.",
      "Keep a reserve for future maintenance; construction price is not the complete cost."
    ],
    "relatedLinks": [
      {
        "label": "Open Infrastructure",
        "to": "/dashboard/infrastructure"
      },
      {
        "label": "Facility levels and specialist buildings",
        "to": "/dashboard/manual?section=facilities-overview-deep"
      },
      {
        "label": "Construction and cancellation",
        "to": "/dashboard/manual?section=facility-jobs-deep"
      },
      {
        "label": "Vehicles and garage",
        "to": "/dashboard/manual?section=assets-deep"
      },
      {
        "label": "Budget planning",
        "to": "/dashboard/manual?section=finance-health-deep"
      }
    ]
  },
  {
    "id": "calendar-race-detail",
    "category": "Calendar and Races",
    "title": "Calendar — Planning Your Racing Season",
    "subtitle": "Find suitable races and manage each entry from application to start.",
    "overview": "Use Season to plan your club's time and Races to find competitions. An application, an accepted entry and a completed Race Plan are three different steps.",
    "details": [
      "Start by checking the current in-game date. All race deadlines follow game time, not the date or time on your computer.",
      "Open Calendar and choose Season for a day-by-day overview or Races for the list of competitions. Open an individual race to inspect its dates, category, entry rules and route.",
      "Choose races that suit the club's competition level and the strengths of its available riders. A prestigious race is not necessarily a good entry if the squad is tired or the trip is too expensive.",
      "Check the application opening and closing dates, team announcement and rider submission deadline separately. They are different milestones; use the dates displayed for the particular race.",
      "After applying, watch the entry status. Acceptance reserves a team place; it does not submit riders, staff, equipment or tactics for you.",
      "National individual championships and national-association selections follow separate entry systems. A race appearing in Calendar does not mean your ordinary club can apply.",
      "Use Race Preparation after acceptance, and Race Detail for the route, participants and eventual official results."
    ],
    "relatedLinks": [
      {
        "label": "Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      }
    ]
  },
  {
    "id": "race-preparation",
    "category": "Calendar and Races",
    "title": "Race Preparation — From Accepted Entry to Race Ready",
    "subtitle": "Prepare the whole race first, then its individual stages.",
    "overview": "Acceptance reserves your team's place. Race Preparation determines who actually travels and how the team will race.",
    "details": [
      "Open Accepted Races and select the event. Check when Race Plan opens, the rider deadline and the current submission status.",
      "The Race Plan covers the entire event: participating squad, riders, staff, vehicles, equipment setup, supply reservations and costs. Stage Plans cover individual stages and open after submission.",
      "Saving a Race Plan creates a draft. It does not charge the race costs or lock the selected resources. Refresh Quote to validate your latest selections before submitting.",
      "Submitting confirms the race package, charges applicable costs and locks the selected riders, staff and assets. Check the confirmation and resulting status rather than assuming a saved draft is submitted.",
      "At the rider deadline, the game fills missing lineups for accepted regular club races with the minimum number of eligible riders, retaining valid saved selections. Normal race costs apply, but no missed-selection fine or commitment deduction. If too few riders qualify, the team is withdrawn without that penalty.",
      "Automatic deadline processing is a safety net, not a substitute for preparation. Missing optional support, equipment choices and tactical plans can leave the team poorly prepared.",
      "After submission, open Stage Plans and check saved and usable stages, missing supplies and tactical warnings. Revisit upcoming stages after each result while editing remains available.",
      "National and youth events may use separate preparation flows. Follow the specific event's rules and deadlines."
    ],
    "relatedLinks": [
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Stage supply planning and Fast Purchase",
        "to": "/dashboard/manual?section=race-supplies-deep"
      }
    ]
  },
  {
    "id": "team-ranking",
    "category": "Rankings and Statistics",
    "title": "Team Ranking — Read Your Division Standings",
    "subtitle": "Understand international points, ranking order and season-end zones.",
    "overview": "Team Ranking shows the sporting position of your club in its competition. The table is a current-season view, not a guarantee of the final season outcome. Use your own division to judge progress rather than comparing rank numbers from unrelated divisions.",
    "facts": [
      {
        "label": "Senior tiers",
        "value": "WorldTeam, ProTeam, Continental, Amateur"
      },
      {
        "label": "Competition zones",
        "value": "Green direct promotion; blue playoff; red relegation"
      },
      {
        "label": "Ranking order",
        "value": "Active status, international points, completed races, reputation, name"
      }
    ],
    "details": [
      "Open Team Ranking and select the tier and division. Your own club is highlighted when it appears in the selected standings. Click a club to inspect its public profile and return to the competition table.",
      "International points come from official ranking-point awards attached to eligible race results. The award ledger distinguishes one-day finishes, stage finishes, leader-day awards final general classification and final jersey podiums. Read the actual points and result breakdown for an event rather than assuming every finish earns points.",
      "Sprint and mountain points determine your place in the race. They do not convert directly into international points. In every stage race, the first three riders in the final points and mountains classifications earn 20%, 12% and 8% of the overall winner’s international points, respectively. The young rider podium earns 10%, 6% and 4%. Round each award to the nearest whole point, rounding halves up. The rider and team each receive the full award. A rider who wins both the mountains and young rider classifications in a 2.2 tour earns 8 + 4 = 12 international points for each. Check Results → Prize money and international points → Rewards by position before the race.",
      "Active clubs rank ahead of inactive clubs. Within the active group, more international points rank first; ties are broken by more completed races, higher race reputation and alphabetical team name. The interface uses club ID as the final deterministic fallback when names also match.",
      "Inactive or season-end-removal-pending clubs can remain in the current standings, with zero effective current-season points and tie-break values, below active clubs. This does not erase their historical race results or previously archived standings.",
      "Green, blue and red rows identify current direct-promotion, playoff and relegation zones respectively. They are projections based on the standings until the season transition is confirmed. Open the season-end rules to see your division's specific positions.",
      "Past Winners shows completed division champions where historical data exists. The team ranking is separate from individual rider rankings, National Championships, World Nations and youth competition standings."
    ],
    "tips": [
      "Compare your points with the teams immediately above and below you.",
      "Choose races your squad can score in consistently; participation alone does not guarantee points."
    ],
    "relatedLinks": [
      {
        "label": "Open Team Ranking",
        "to": "/dashboard/team-ranking"
      },
      {
        "label": "Open Statistics",
        "to": "/dashboard/statistics"
      },
      {
        "label": "Competition pyramid",
        "to": "/dashboard/manual?section=ranking-tiers-deep"
      },
      {
        "label": "Promotion and relegation",
        "to": "/dashboard/manual?section=promotion-relegation-deep"
      },
      {
        "label": "Statistics",
        "to": "/dashboard/manual?section=statistics-deep"
      }
    ]
  },
  {
    "id": "statistics-team-profile",
    "category": "Rankings and Statistics",
    "title": "Statistics and Public Team Profiles",
    "subtitle": "Compare current performance, historical results and the information available about rivals.",
    "overview": "Statistics gives a wider view of teams and riders than a single division table. Public profiles provide identity, roster and sporting context, while private rider information remains subject to access and scouting rules.",
    "facts": [
      {
        "label": "Team views",
        "value": "Current and History"
      },
      {
        "label": "Rider views",
        "value": "Rankings and Breakdown"
      },
      {
        "label": "Points",
        "value": "International, sprint and climbing statistics"
      }
    ],
    "details": [
      "Use Statistics > Teams > Current to compare the current season's team points. Filter by relevant tier or division. Use Team Ranking for official division position, tie-break order and promotion zones; a wider statistics comparison is not the same competition table.",
      "Open Teams > History for completed seasons and division winners where archived data is available. If there are no previous completed seasons, an empty history is not proof that the current season has no results.",
      "Use Riders > Rankings and Breakdown to compare current-season riders and sprint or climbing scoring. Filter to suitable riders and inspect their public profiles. Points measure recorded performance, not exact skills or future potential.",
      "Public Team Profile can show name, country, tier, division, kit, sponsors, public roster, points and recent race results. Some information is intentionally limited. Do not infer hidden salary, fatigue, skills or transfer value from a missing value; use authorized scouting and the rider profile.",
      "A team profile is useful when studying opponents, but sponsor indicators such as a monthly equivalent are not proof of monthly cash payments. For your own financial decisions use Finance and the actual ledger.",
      "Use the reporting control for genuine moderation concerns when available. For a wrong ranking, record the season, division, race result and points difference and report the issue rather than assuming an opponent cheated."
    ],
    "tips": [
      "Use statistics to find candidates and profiles to understand the context of their results."
    ],
    "relatedLinks": [
      {
        "label": "Open Statistics",
        "to": "/dashboard/statistics"
      },
      {
        "label": "Open Team Ranking",
        "to": "/dashboard/team-ranking"
      },
      {
        "label": "Statistics detailed guide",
        "to": "/dashboard/manual?section=statistics-deep"
      },
      {
        "label": "Scouting",
        "to": "/dashboard/manual?section=scouting-deep"
      },
      {
        "label": "Team profile",
        "to": "/dashboard/manual?section=team-profile-deep"
      }
    ]
  },
  {
    "id": "transfers-scouting",
    "category": "Transfers",
    "title": "Transfers, Free Agents, Negotiations and Scouting",
    "subtitle": "Find the right rider, understand the costs and complete the signing.",
    "overview": "Recruitment starts with a gap in your squad, not a rider's Overall rating. Use the market to identify suitable candidates, scouting to understand their abilities and negotiations to agree terms that the club can afford.",
    "facts": [
      {
        "label": "Transfer-listed rider",
        "value": "Club-to-club agreement, then rider contract"
      },
      {
        "label": "Free agent",
        "value": "Direct rider contract negotiation"
      },
      {
        "label": "Contract duration",
        "value": "1–5 in-game seasons in transfer negotiations"
      }
    ],
    "details": [
      "Before browsing the market, check your race calendar, squad roles, current contracts and available roster places. Decide whether you need an immediate specialist, a reliable helper or a young rider to develop. A high Overall does not necessarily solve the sporting problem.",
      "Open Transfers > Riders and choose Transfer List or Free Agents. Filter the market for relevant candidates. Compare age, current ability, specialist skills, contract expectations and potential where information is available. The Staff market is a separate recruitment route.",
      "Use the external rider profile to request scouting when you need more information. Choose an available scout and check estimated completion time, report quality and any Coin cost before starting. A report may give ranges rather than precise values.",
      "Keep a shortlist of realistic alternatives where the feature is available. Some shortlist, saved-search and financial intelligence features have separate access limits or unlocks; follow the access information shown in the game.",
      "For a transfer-listed rider, agree the fee with the selling club before negotiating the rider's contract. A free agent has no selling-club fee, but both routes can involve signing bonuses, agent fees and weekly salary.",
      "Compare the complete cost before submitting: transfer fee (if any), signing bonus, agent fee and wages for the intended contract length. Keep enough cash for existing contracts, race costs and supplies.",
      "Review negotiation feedback and the remaining attempts or expiry. Acceptance of an offer is not necessarily the final signing; complete the confirmation shown by the game and check the resulting contract and squad."
    ],
    "tips": [
      "Scout realistic expensive targets first; do not pay for reports on riders your club cannot afford or attract.",
      "Avoid relying on a single target. An alternative who fits your race programme may be cheaper and easier to sign."
    ],
    "relatedLinks": [
      {
        "label": "Open Transfers",
        "to": "/dashboard/transfers"
      },
      {
        "label": "Open Scouting",
        "to": "/dashboard/scouting"
      },
      {
        "label": "Transfer-listed riders",
        "to": "/dashboard/manual?section=transfer-list-deep"
      },
      {
        "label": "Free agents",
        "to": "/dashboard/manual?section=free-agents-deep"
      },
      {
        "label": "Negotiation guide",
        "to": "/dashboard/manual?section=transfer-negotiation-deep"
      },
      {
        "label": "Scouting reports",
        "to": "/dashboard/manual?section=scouting-deep"
      }
    ]
  },
  {
    "id": "finance",
    "category": "Finance",
    "title": "Finance Overview, Transactions and Taxes",
    "subtitle": "Understand your balance, actual operating costs and future obligations.",
    "overview": "A club needs cash to pay its obligations, but a large balance alone does not mean the club is financially healthy. Finance helps you understand where the money came from, what it has been spent on and what you can afford next.",
    "facts": [
      {
        "label": "Finance views",
        "value": "Overview, Sponsors, Transactions, Tax, Team Policies & Operations"
      },
      {
        "label": "Overview periods",
        "value": "Daily, weekly, monthly and current season"
      },
      {
        "label": "Statement history",
        "value": "Recent 30 in-game days; archive up to six in-game months"
      }
    ],
    "details": [
      "Start with Overview and Finance Health. Check the cash balance, operating income, operating expenses and the period selected. A good day or week may reflect a large sponsor payment rather than sustainable recurring income.",
      "Use the daily, weekly, monthly or season view to compare expenses and income over a relevant period. The current-season report summarizes income, expenses and debt movement; season history is useful for comparing completed periods where records are available.",
      "Income can include sponsor payments, earned objective rewards, race prizes and transfer proceeds. Expenses include rider and staff wages, race participation and travel, supplies, maintenance, taxes, contracts, training camps and infrastructure. Not all income is recurring, and not every expense occurs every week.",
      "Main and secondary sponsor guaranteed amounts are paid at signing. Do not count monthly equivalents as further payments. Technical equipment funds and unearned bonus pools are not immediately spendable cash.",
      "Emergency borrowing increases your cash balance but is excluded from operating income. Principal repayments decrease your balance but are excluded from operating expenses; interest is a real expense. Read the separate debt information as well as operating cashflow.",
      "Use Transactions to identify specific entries by game date, amount and type. Tax shows the current taxable gross income, expected tax, withheld amounts and monthly audits. Account Coins are separate from club cash.",
      "Before committing to a purchase, estimate upcoming wages, travel, policies, taxes and any emergency debt instalments. Compare those obligations with current cash and income you can reasonably expect to receive before they fall due.",
      "Premium financial planning tools, where available, let you model scenarios rather than actually spend money. An estimate is not a guarantee of future income or a substitute for checking current obligations."
    ],
    "tips": [
      "Review Finance before expensive signings or upgrades, not only after the balance falls.",
      "Use a cash reserve rather than relying on an emergency loan."
    ],
    "relatedLinks": [
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Open Transactions",
        "to": "/dashboard/finance?tab=transactions"
      },
      {
        "label": "Operating cashflow and budget planning",
        "to": "/dashboard/manual?section=finance-health-deep"
      },
      {
        "label": "Tax and monthly audits",
        "to": "/dashboard/manual?section=tax-deep"
      },
      {
        "label": "Emergency loans",
        "to": "/dashboard/manual?section=liquidation-deep"
      },
      {
        "label": "Sponsor payments",
        "to": "/dashboard/manual?section=sponsors-deep"
      }
    ]
  },
  {
    "id": "sponsors-policies",
    "category": "Finance",
    "title": "Sponsors, Technical Sponsors and Team Policies",
    "subtitle": "Separate guaranteed income, conditional rewards and operating expenses.",
    "overview": "Sponsors help finance the club. The guaranteed payment, possible objective rewards and restricted equipment support are different forms of value. Team policies, by contrast, influence the club's expenses and sporting support.",
    "facts": [
      {
        "label": "Sponsor slots per season",
        "value": "1 main, 3 secondary, 1 technical"
      },
      {
        "label": "Main and secondary guaranteed amount",
        "value": "Paid at signing"
      },
      {
        "label": "Technical sponsor",
        "value": "Immediate cash plus restricted equipment fund"
      }
    ],
    "details": [
      "Open Finance > Sponsors and review the current season's signed sponsors and available offers. The page refreshes daily offers when loaded. If a category already has its active sponsor or all secondary slots are filled, you cannot simply sign another offer in that category.",
      "Use the available offer cards to compare terms. The current sponsor screen provides a Sign Offer action, not the same editable salary-and-fee negotiation process as rider transfers. Review the displayed terms, season coverage, guaranteed payment and objectives before signing.",
      "Main sponsors can provide an immediate guaranteed payment and a conditional bonus pool. Secondary sponsors provide extra guaranteed support; a displayed monthly equivalent is a comparison figure, not another monthly payment on top of the guaranteed cash.",
      "Technical sponsor offers split their contract value into an immediate cash component and an equipment fund that finances eligible sponsor-branded discounts. The fund is not spendable club cash and unused support expires at season end.",
      "A naming-rights main sponsor may pay more in exchange for a temporary season display name and branding restrictions. Read the proposed name and lock conditions before accepting.",
      "Use guaranteed payments actually received as part of your cash budget. Do not spend expected objective rewards before they are earned and paid. Review Finance transactions and applicable tax when checking the cash retained.",
      "Team Policies and Operations are separate from sponsor contracts. Travel, accommodation, logistics, rider housing, nutrition, recovery and bonus policies can improve support but create costs. Check the weekly or monthly estimates and upcoming trip forecasts before upgrading."
    ],
    "tips": [
      "Sign suitable sponsor offers before making major purchases, but keep a reserve for running costs.",
      "Compare the value you can actually use rather than the largest advertised contract total."
    ],
    "relatedLinks": [
      {
        "label": "Open Sponsors",
        "to": "/dashboard/finance?tab=sponsors"
      },
      {
        "label": "Sponsor types and payments",
        "to": "/dashboard/manual?section=sponsors-deep"
      },
      {
        "label": "Objectives and naming rights",
        "to": "/dashboard/manual?section=sponsor-objectives-deep"
      },
      {
        "label": "Technical sponsor equipment fund",
        "to": "/dashboard/manual?section=technical-sponsor-deep"
      },
      {
        "label": "Team policies",
        "to": "/dashboard/manual?section=team-policies-deep"
      }
    ]
  },
  {
    "id": "emergency-liquidation",
    "category": "Finance",
    "title": "Emergency Rescues, Debt and Club Liquidation",
    "subtitle": "Automatic emergency funding is limited and expensive.",
    "overview": "The emergency rescue system may fund a mandatory payment that your club cannot otherwise cover. It is a last-resort mechanism, not a normal borrowing strategy or a reward.",
    "facts": [
      {
        "label": "Lifetime rescue limit",
        "value": "3 per club lifecycle"
      },
      {
        "label": "Standard loan principal",
        "value": "50,000 club cash"
      },
      {
        "label": "Standard repayment",
        "value": "15,000 per in-game week for five payments"
      },
      {
        "label": "Liquidation risk",
        "value": "An uncovered mandatory obligation when rescue capacity is exhausted"
      }
    ],
    "details": [
      "A mandatory payment failure can trigger an automatic rescue. The standard loan provides 50,000 cash, with 10,000 principal and 5,000 interest due per in-game week. Check the actual loan dates and terms in Overview > Emergency Debt.",
      "Five standard payments total 75,000: 50,000 principal and 25,000 interest. A rescue can therefore make future cashflow much more difficult. If repayments overlap, add the amounts due across all active loans.",
      "The rescue counter is limited to three; repaying a loan does not restore a used rescue in the same club lifecycle. If one mandatory payment is still too large, the system may use more than one rescue in order to cover it. Another uncovered obligation after the limit is reached can trigger liquidation.",
      "Liquidation blocks normal club gameplay. The liquidation screen shows available status information, including rescue count and reason. The account itself and its account-level Coins are separate from the closed club.",
      "The current liquidation screen offers Restart Team and Create New Club. Restart Team has an implemented confirmation flow, subject to eligibility and successful processing. Read what is retained and lost before confirming; it is a destructive sporting reset, not a way to restore an old roster or undo a payment.",
      "See the detailed debt guide for repayments, the difference between cashflow and operating costs, and the consequences of restarting or creating a new club."
    ],
    "tips": [
      "Act after the first rescue; do not wait until all three are used.",
      "Keep enough cash for the full next mandatory payment, not just the interest."
    ],
    "relatedLinks": [
      {
        "label": "Open Overview",
        "to": "/dashboard/overview"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Detailed emergency loan and liquidation rules",
        "to": "/dashboard/manual?section=liquidation-deep"
      },
      {
        "label": "Finance health",
        "to": "/dashboard/manual?section=finance-health-deep"
      }
    ]
  },
  {
    "id": "support-account",
    "category": "Support and Account",
    "title": "Help, Support and Account Assistance",
    "subtitle": "Choose the right support channel for your question or problem.",
    "overview": "Use the manual to understand game mechanics, Help for available guidance, the bug-report action for technical issues and Contact Us for private support. Community discussion and account settings have their own pages.",
    "facts": [
      {
        "label": "Technical issue",
        "value": "Page-specific Bug Report action"
      },
      {
        "label": "Private support",
        "value": "Contact Us form or official support email"
      },
      {
        "label": "Community discussion",
        "value": "Forum page links to Discord"
      },
      {
        "label": "Resolution follow-up",
        "value": "Inbox feedback on the original bug report"
      }
    ],
    "details": [
      "Start with Help and the relevant manual chapter when you are unsure how a mechanic works. The FAQ addresses common race-entry, preparation, finance, equipment and staffing problems.",
      "For an unexpected technical behavior, use the Bug Report action from the affected page. Describe what happened, what should have happened and the steps needed to reproduce it. Add a useful screenshot when available.",
      "For private account, billing or general support, use Contact Us. The form is connected to the server-side contact service; check the submission status rather than assuming a message was sent just because the form was opened.",
      "For a genuine moderation concern involving a player or club, use the Report Player or Team action where available. A surprising race result alone is not proof of misconduct.",
      "Open Forum for the official Discord community link. Use public channels for game questions and community discussion, not private account or billing details.",
      "Check Inbox for administrator messages and bug-resolution feedback. Test a reported fix before confirming it, or reopen the existing report with details if the problem persists.",
      "Use My Profile for login details and password recovery and Preferences for notification and development settings. A restart or shutdown is a separate destructive action and should not be used to resolve ordinary support problems."
    ],
    "relatedLinks": [
      {
        "label": "Open Contact Us",
        "to": "/dashboard/contact-us"
      },
      {
        "label": "Open Forum",
        "to": "/dashboard/forum"
      },
      {
        "label": "Open Inbox",
        "to": "/dashboard/inbox"
      },
      {
        "label": "Open Help",
        "to": "/dashboard/help"
      },
      {
        "label": "Support and bug reporting",
        "to": "/dashboard/manual?section=contact-forum-support"
      },
      {
        "label": "My Profile",
        "to": "/dashboard/manual?section=profile-settings"
      },
      {
        "label": "Preferences",
        "to": "/dashboard/manual?section=preferences-notifications"
      }
    ]
  },

  {
    "id": "public-home-beta",
    "category": "Getting Started",
    "title": "Entering the Game — Registered Accounts and Guest Testing",
    "subtitle": "Choose ordinary registration or try the game temporarily when guest access is available.",
    "overview": "The public home page provides information and access to the game. Registered managers can sign in to their existing club; the optional guest mode is a time-limited test of the actual game, not a permanent anonymous account.",
    "facts": [
      {
        "label": "Guest test duration",
        "value": "14 real-world days"
      },
      {
        "label": "Guest introductory Premium window",
        "value": "First 7 real-world days"
      },
      {
        "label": "Guest registration deadline",
        "value": "Before the 14-day test expiry; unregistered teams scheduled for removal on day 15"
      }
    ],
    "details": [
      "Register or sign in from the homepage. Complete any required email verification and club creation. Existing registered managers should use the same sign-in method and account so they return to their existing team.",
      "If the Test Account option is available, follow the guest creation and verification steps. The test period starts with the official guest club lifecycle. The countdown on the dashboard uses real time, not the game calendar.",
      "The first seven real-world days are the guest introductory Premium period; the remaining test period allows standard gameplay within the account's restrictions. Some features require permanent registration or paid Premium and are not enabled merely by guest trial access.",
      "To keep your test team, use Register / Keep my team in the guest dashboard before the deadline. Complete verification and final registration in the same original browser/session. Do not create a separate ordinary account if your intention is to preserve the existing guest team.",
      "For email conversion, link your email, open the verification message in the same browser and set a password to finish the process. Where available, you can instead link Google through the guest registration flow. Check the final registered-manager confirmation; simply opening a verification link is not necessarily the completed conversion.",
      "Successful conversion retains the existing account/team identity and its sporting progress, riders, equipment, finances and results; it does not restart the original guest lifecycle clocks. Check the actual Premium entitlement date displayed after conversion rather than assuming another automatic trial.",
      "If registration is not completed before expiry, access to the guest team ends and the unregistered team is scheduled for removal on day 15. Completed race history is retained; the expired test team cannot be restored through the ordinary registration flow. If a conversion error occurs before expiry, retain the original session and contact support.",
      "The registered welcome trial is separate from guest access. Eligible new registered accounts can receive 20 welcome Coins and seven real-world days of complimentary Premium under the displayed offer. Neither trial automatically starts recurring billing.",
      "Use the signed-in dashboard to manage your club. The public home page shows shared game-calendar information; it does not show all your private resources or obligations."
    ],
    "tips": [
      "Register early if you want to keep a guest team; do not wait until its final minutes.",
      "Keep access to your original browser/session until the conversion is confirmed."
    ],
    "relatedLinks": [
      {
        "label": "Open Overview",
        "to": "/dashboard/overview"
      },
      {
        "label": "Club creation",
        "to": "/dashboard/manual?section=club-creation-route"
      },
      {
        "label": "Premium and Billing",
        "to": "/dashboard/manual?section=pro-packages-deep"
      },
      {
        "label": "First days as a manager",
        "to": "/dashboard/manual?section=quick-start"
      }
    ]
  },
  {
    "id": "sidebar-footer-layout",
    "category": "Getting Started",
    "title": "Finding Your Way Around the Game",
    "subtitle": "Which menu to use for each management decision.",
    "overview": "The sidebar is the main route to your club's management pages. On smaller screens, open the navigation menu when the sidebar is hidden. You can use Overview to get to the most urgent tasks without searching through every section.",
    "details": [
      "Squad is for your existing riders. Open Training to manage their workload and development. For staff appointments and contracts, use Staff; for new riders and recruitment, use Transfers and Scouting.",
      "Calendar is where you look for races and their dates. Race Preparation is where you choose your lineup and prepare the team after acceptance. If your application is still pending, you should check its status rather than trying to create a Stage Plan.",
      "Equipment is for gear, setups, Inventory, Market and Race Supplies. Infrastructure is for facilities and assets. Finance is where you check the cash needed for those decisions, along with sponsors, transactions, taxes and team policies.",
      "Team Ranking, National Ranking and Statistics show different kinds of results and competition information. National Association is the area for national-team management. Youth Academy and Premium Center have their own access requirements; a locked feature is not necessarily a game error.",
      "The footer contains the game clock. Use Game Time and Deadlines to work out how much time you have left. If an action is temporarily unavailable, read its warning or requirement first; the reason may be a deadline, an access restriction or another condition.",
      "Report bug is available in the sidebar. If something is not working, include the page, the action you attempted, the expected result and what actually happened. A screenshot and the race or rider name are especially helpful when the issue is difficult to reproduce."
    ],
    "tips": [
      "If you are looking for account settings or help rather than a team-management page, use the profile menu at the top."
    ],
    "relatedLinks": [
      {
        "label": "Game Time and Deadlines",
        "to": "/dashboard/manual?section=game-time"
      },
      {
        "label": "Header and profile menu",
        "to": "/dashboard/manual?section=top-menu"
      },
      {
        "label": "Open Help",
        "to": "/dashboard/help"
      }
    ]
  },
  {
    "id": "profile-settings",
    "category": "Coins and Account",
    "title": "My Profile — Account Details and Password Recovery",
    "subtitle": "Manage your own login and profile without changing club identity.",
    "overview": "My Profile contains user information, not the team name, logo or jersey. Keep login details current so you can recover access to your existing club.",
    "facts": [
      {
        "label": "Username",
        "value": "3–24 characters; letters, numbers and underscores"
      },
      {
        "label": "Birthday",
        "value": "Read-only after saving; eligible accounts with a missing birthday can enter it once"
      },
      {
        "label": "Password",
        "value": "Password-reset email to authenticated account address"
      }
    ],
    "details": [
      "Open My Profile to review your username, account email, first name, last name, city and country as available. Username input is normalized by trimming, converting spaces to underscores and removing unsupported characters. Save changes and read any validation message.",
      "An email change is an authentication action and may need confirmation. Use an address you control and complete the requested verification. A profile save is not proof that a new login email has already been confirmed.",
      "To change your password, request the password-reset message from My Profile. Open the link sent to the authenticated account email and choose the new password on the reset page. Keep the password private and do not send reset links to support.",
      "Birthday is normally saved once and locked. Converted guest accounts and direct Google signups with a genuinely missing birthday can have a one-time entry option; it locks after saving. Linking Google later does not unlock a previously stored birthday. Enter the date correctly before confirming.",
      "Club name, logo and jersey are managed separately in club identity settings. Country or identity options in the personal profile should not be confused with a club competition transfer or national eligibility change.",
      "Use Preferences for notification and development settings and the team Danger Zone. A password reset, team restart and team shutdown are different operations."
    ],
    "tips": [
      "Keep access to your verified email address.",
      "Never include passwords or reset links in a support report."
    ],
    "relatedLinks": [
      {
        "label": "Open My Profile",
        "to": "/dashboard/my-profile"
      },
      {
        "label": "Open Preferences",
        "to": "/dashboard/preferences"
      },
      {
        "label": "Account entry and guest testing",
        "to": "/dashboard/manual?section=public-home-beta"
      },
      {
        "label": "Club identity",
        "to": "/dashboard/manual?section=club-identity"
      }
    ]
  },
  {
    "id": "preferences-notifications",
    "category": "Coins and Account",
    "title": "Preferences — Notifications, Development Services and Team Actions",
    "subtitle": "Review optional settings and distinguish destructive team actions.",
    "overview": "Preferences controls notification groups, the Developing Team service and team-level Danger Zone actions. Review the effect of each setting before saving or confirming.",
    "facts": [
      {
        "label": "Developing Team",
        "value": "60 game days, paid Premium, configured 50 Coins activation/seasonal renewal"
      },
      {
        "label": "Shutdown confirmation",
        "value": "DELETE"
      },
      {
        "label": "Restart confirmation",
        "value": "RESTART"
      }
    ],
    "details": [
      "Open Preferences and review the notification groups available for your account. Choose which optional notifications you want to receive; continue checking race, contract and other deadlines directly in the game.",
      "Review Developing Team status, eligibility, cost, balance, current season, renewal and movement-window information. Paid Premium and seasonal Coin renewal are separate requirements. See the dedicated development guide before enabling auto-renewal or allowing it to expire.",
      "Restart Team opens the implemented shared confirmation dialog. Read what the server permits and what would be reset. A successful restart is destructive to sporting progression and is not the same as ordinary promotion, login recovery or correcting a transaction.",
      "Shut Down Team is a separate server-side action requiring a valid session and the confirmation word DELETE. Read the actual confirmation and consequences; do not use it to troubleshoot a temporary login, billing or race issue.",
      "If a team action is rejected, record the displayed reason and contact support when appropriate. Do not repeat destructive requests or attempt to circumvent an access restriction."
    ],
    "tips": [
      "Review seasonal development renewals well before the season changes.",
      "Keep normal account settings separate from destructive team actions."
    ],
    "relatedLinks": [
      {
        "label": "Open Preferences",
        "to": "/dashboard/preferences"
      },
      {
        "label": "Developing Team",
        "to": "/dashboard/manual?section=developing-team"
      },
      {
        "label": "Emergency loans and restart",
        "to": "/dashboard/manual?section=liquidation-deep"
      },
      {
        "label": "My Profile",
        "to": "/dashboard/manual?section=profile-settings"
      }
    ]
  },
  {
    "id": "invite-friends",
    "category": "Coins and Account",
    "title": "Invite Friends and Community Voting Rewards",
    "subtitle": "Earn optional rewards through qualifying referrals and consecutive voting days.",
    "overview": "Referral rewards and the Community Voting Challenge are different programmes. Each has its own qualifying action, status and server-confirmed wallet credits. Neither requires ordinary gameplay to be paid.",
    "facts": [
      {
        "label": "Referral activity reward",
        "value": "2 Coins after activity on 3 distinct real days"
      },
      {
        "label": "Referral paid reward",
        "value": "40 Coins once after the first qualifying Premium or Coin package purchase"
      },
      {
        "label": "Voting milestones",
        "value": "Day 2: 3 Coins; day 4: 3 Coins; day 7: 4 Coins"
      },
      {
        "label": "30 consecutive voting days",
        "value": "45 Coins total, plus 10 days of limited Premium"
      }
    ],
    "details": [
      "Open Invite Friends, copy your personal referral link and share it with someone who wants to try the game. Follow the referral activity list to see whether the referred account has completed the required actions. A link click or registration by itself is not a paid conversion.",
      "The current referral programme awards 2 Coins when the referred player records qualifying activity on three distinct real-world days. A separate one-time reward of 40 Coins applies when that player first buys Premium or a Coin package. Subsequent purchases by the same referral do not repeat the first-conversion reward.",
      "Check the activity and paid-conversion status and corresponding wallet entries. User and club information can be masked for privacy. If a referral is not credited, check the actual status before contacting support.",
      "Open the community voting panel and accept the participation rules to enrol. The authenticated server reward flow requires an eligible registered account with confirmed email; guest accounts cannot claim. Use the required enabled voting sites shown in the panel rather than assuming every listed site counts toward the daily challenge.",
      "Complete the real vote on each required site. Where self-confirmation is supported, start the vote, return to the panel, wait for the server-controlled 30-second confirmation interval and confirm the completed vote honestly. Some providers use their own verification. Opening a link alone does not award Coins.",
      "Daily completion is based on the UTC calendar day, not the in-game calendar. The current challenge uses six required provider completions; duplicate completions for the same day do not create extra daily progress. Follow the displayed provider availability, countdown and confirmation status.",
      "A seven-day cycle credits 3 Coins on day 2, 3 on day 4 and 4 on day 7, for 10 Coins total. Completed rewards already credited remain in the wallet; missing a day interrupts the streak and can remove unearned pending progress. The weekly cycle restarts after completion.",
      "The thirty-consecutive-day challenge awards 45 Coins in total across its milestones and completion, not an additional 45 on top of the weekly milestone credits, and a 10-day limited Premium voucher. The server may queue redemption while paid access is active. Limited Premium does not automatically satisfy paid-Premium development requirements.",
      "OnlineSportManagers is an optional rating, separate from the rewarded daily challenge. Its confirmation has a five-real-day interval and earns no challenge Coins or Premium. Other community links without verification are also not guaranteed reward sources.",
      "After a successful milestone, check the reward confirmation and the Coin ledger. If confirmation is pending, reopen or refresh the panel; the server restores eligible pending intents. Do not repeatedly claim or pretend to have voted. If a site is unavailable, follow the displayed status and contact support if required."
    ],
    "tips": [
      "Remember the UTC day boundary when keeping a streak.",
      "Use the current panel's required providers; optional ratings do not complete the challenge."
    ],
    "relatedLinks": [
      {
        "label": "Open Invite Friends",
        "to": "/dashboard/invite-friends"
      },
      {
        "label": "Open Premium & Billing",
        "to": "/dashboard/pro-packages"
      },
      {
        "label": "Coin wallet",
        "to": "/dashboard/manual?section=coins"
      },
      {
        "label": "Premium access",
        "to": "/dashboard/manual?section=pro-packages-deep"
      }
    ]
  },
  {
    "id": "pro-packages-deep",
    "category": "Coins and Account",
    "title": "Premium & Billing — Free, Paid Premium and Coin Packages",
    "subtitle": "Compare access, subscription terms, billing and optional development services.",
    "overview": "Free accounts retain the core cycling management game. Premium adds planning, analysis and convenience tools plus access to separately funded development services. Premium does not directly boost rider skills or race-engine strength.",
    "facts": [
      {
        "label": "Billing periods",
        "value": "Monthly, quarterly or yearly, as available in the shop"
      },
      {
        "label": "Paid Premium Coin grants",
        "value": "30 per monthly payment; 90 quarterly or 360 yearly under the displayed plans"
      },
      {
        "label": "Welcome trial",
        "value": "7 real-world days; no payment card or automatic subscription"
      },
      {
        "label": "U23 / U16",
        "value": "Paid Premium plus 50 Coins activation and 50 Coins seasonal renewal each under the configured service rules"
      }
    ],
    "details": [
      "Use Premium & Billing to compare current plans and package prices. The shop displays real-money prices in EUR and reads active billing plans. Prices and availability can change; rely on the current checkout total rather than an old manual price.",
      "Free includes creating a club, core racing and manual management, training, transfers, finance, equipment and infrastructure. Optional Coin services may have charges or access conditions. Premium is not required simply to race and manage a First Squad.",
      "Premium Command Center includes advanced planning workspaces such as Command Summary, Race Strategy Lab and Season Planner. It also offers Transfer Command, Financial Simulator, Sponsor Intelligence, Rider Development Lab, templates and Smart Prefill where enabled. Review proposed plans before saving; the tools do not guarantee results.",
      "The comparison page lists two free shortlist additions per day, then one Coin each for additional Free additions, while Premium offers coin-free additions subject to the active-list limit. It lists world-race replay access as two Coins per race for Free and included for Premium. Check the actual replay access message for the event; access to your own race is not inferred from that world-replay comparison.",
      "Paid monthly Premium includes 30 Coins after each successful monthly payment. For quarterly or yearly plans choose 30 Coins monthly, starting with the first grant and continuing on monthly anniversaries, or the full 90 or 360 Coins immediately, according to the displayed offer. The total for the same paid period is identical.",
      "Choose a plan, review the actual price, billing interval, renewal and Coin delivery selection, then complete the secure checkout. A return from checkout may precede server confirmation. Refresh the billing status and Coin history if processing is pending; do not buy a second subscription to force a refresh.",
      "Current Membership shows plan, access status, paid period end and renewal information. Manage Subscription opens the billing portal for payment details and invoices. Cancel future renewal there; normally access continues until the current paid period ends. A complimentary entitlement is not itself a recurring subscription.",
      "The welcome trial grants eligible registered managers seven real-world days of Premium access without a payment card or automatic billing. When it ends, the core free game continues with the existing club and progress. Guest access has a separate expiry, explained in the guest guide.",
      "Developing Team opens after 60 in-game days; Youth Academy after 90. Both require paid Premium and the configured 50-Coin activation and 50-Coin seasonal renewal. The fee is separate from real-money Premium billing and ordinary operating cash. A free trial or limited voting reward is not paid Premium for these requirements.",
      "Seasonal auto-renewal is separate from recurring subscription renewal. Check Preferences or Development Services, keep enough Coins and verify paid Premium before rollover. Expired access can become read-only and unrenewed programmes can close at season end; review the respective development guide before allowing access to lapse.",
      "Temporary Premium capacity benefits are not necessarily permanent Coin unlocks. Read the exact service quote; complimentary access does not automatically grant the permanent waivers reserved for eligible paid access.",
      "Coin packages are optional one-time purchases. Check the quantity, price and receipt; the wallet ledger confirms the credited Coins. The purchase and subscription invoice histories are different records."
    ],
    "tips": [
      "Use the trial to decide whether the advanced tools are useful before subscribing.",
      "Keep real-world subscription periods, in-game seasonal renewals and account Coin transactions separate."
    ],
    "relatedLinks": [
      {
        "label": "Open Premium & Billing",
        "to": "/dashboard/pro-packages"
      },
      {
        "label": "Open Preferences",
        "to": "/dashboard/preferences"
      },
      {
        "label": "Coin wallet and rewards",
        "to": "/dashboard/manual?section=coins"
      },
      {
        "label": "Developing Team",
        "to": "/dashboard/manual?section=developing-team"
      },
      {
        "label": "Youth Academy",
        "to": "/dashboard/manual?section=youth-academy"
      },
      {
        "label": "Guest accounts and registration",
        "to": "/dashboard/manual?section=public-home-beta"
      }
    ]
  },
  {
    "id": "contact-forum-support",
    "category": "Support and Account",
    "title": "Contact Us, Bug Reports and Community Support",
    "subtitle": "Send an actionable report and follow its resolution through the game.",
    "overview": "Choose the support method that fits the issue. The contact form submits to a server-side service; the page-specific bug-report form records technical reports for administration. Forum links to the Discord community.",
    "facts": [
      {
        "label": "Contact form",
        "value": "Name, email and message; server-side submission"
      },
      {
        "label": "Support email",
        "value": "contact@propelotonmanager.com"
      },
      {
        "label": "Bug screenshot",
        "value": "Optional image, maximum 5 MB"
      },
      {
        "label": "Bug lifecycle",
        "value": "Open → Resolved → Closed or reopened through reporter feedback"
      }
    ],
    "details": [
      "For private general support, open Contact Us and enter your name, a valid email address and a clear message. The current form requires at least ten characters in the message. Include the relevant account or team context without exposing passwords, payment-card information or authentication links.",
      "Submit once and read the returned success or error status. The server-side service is designed to store a private administrative copy and deliver an email through the configured mail service. A successful submission is not a guarantee of an immediate reply. If it reports an error, follow the message or use the official support email.",
      "For a technical problem, open the Bug Report action on the affected game page. Choose the appropriate issue type and severity, explain the problem and fill in expected result, actual result and reproduction steps. The form records page context and browser/viewport information automatically.",
      "Add the relevant in-game date, affected club, rider, race or stage and the precise action you performed. If appropriate, attach an image up to 5 MB. Screenshots are stored for restricted administrative review; crop or redact unrelated personal information before uploading.",
      "A useful example: on Race Preparation, Stage 2 of the named race, the stock check showed 36 missing bidons. I pressed Fast Purchase, the balance changed, but the stock check still showed 36 missing after refresh. Expected: stock updates without resetting the saved draft. Include the game date and before/after details.",
      "Check the successful report confirmation. If the issue has already been reported, avoid creating multiple copies just to request an update. When an administrator sends a resolution in Inbox, test it and choose Issue fixed or Issue still exists. The second action records your explanation and reopens the original report.",
      "For moderation issues, use Report Player or Team when available, select the appropriate reason and provide factual evidence. Use the technical report form for a game bug instead. Do not publicly accuse another manager based on an unexplained result.",
      "Forum provides the official Discord invitation for public questions and community discussion. Use the game's private support channels for account access, payment concerns and sensitive reports.",
      "Help contains the manual, FAQs and existing tutorial entry points. Use the relevant chapter first for questions about rules. If the rules and observed behavior conflict, provide a precise report rather than relying on assumptions."
    ],
    "tips": [
      "A reproducible report is more useful than a long complaint without dates or steps.",
      "Confirm a fix only after retesting the original behavior."
    ],
    "relatedLinks": [
      {
        "label": "Open Contact Us",
        "to": "/dashboard/contact-us"
      },
      {
        "label": "Open Forum",
        "to": "/dashboard/forum"
      },
      {
        "label": "Open Inbox",
        "to": "/dashboard/inbox"
      },
      {
        "label": "Inbox resolution feedback",
        "to": "/dashboard/manual?section=inbox-deep"
      },
      {
        "label": "Notification Center",
        "to": "/dashboard/manual?section=notification-center-deep"
      },
      {
        "label": "Race application FAQ",
        "to": "/dashboard/manual?section=faq-application-blocked"
      },
      {
        "label": "Finance FAQ",
        "to": "/dashboard/manual?section=faq-money"
      }
    ]
  },
  {
    "id": "club-creation-route",
    "category": "Club Identity",
    "title": "Club Creation and Returning to Your Team",
    "subtitle": "Understand account creation, club creation and guest conversion.",
    "overview": "Your login identifies your user account; a club is the sporting organization attached to that account. Creating a second login is not the way to recover or convert an existing team.",
    "facts": [
      {
        "label": "Registered account without a club",
        "value": "Create Club flow"
      },
      {
        "label": "Account with a club",
        "value": "Club Overview, subject to access status"
      }
    ],
    "details": [
      "Sign in using the same account used to create your team. If you have no club, the game directs you to Create Club; otherwise it normally opens Overview. A liquidated or expired guest account can instead show its specific access screen.",
      "Follow the club creation steps and review the current starting resources and competition provided by the game. Starting resources depend on the applicable configuration; do not assume a higher tier's package is available to every new manager.",
      "A guest who wants to keep an existing test club must use the guest registration/conversion action, not the ordinary Create Club route. Finish conversion on the original account before expiry. The server confirms the existing identity; do not create duplicate accounts to bypass an error.",
      "After creation or conversion, check club identity, competition, squad, Finance and equipment on the dashboard. Read the current entitlement and any access restrictions. The special approved guest-conversion placement procedure is not a general promotion benefit.",
      "If an existing club is missing after sign-in, verify the login method and account before creating another team. If the correct account still cannot access its team, report the issue without exposing credentials."
    ],
    "relatedLinks": [
      {
        "label": "Guest and registered accounts",
        "to": "/dashboard/manual?section=public-home-beta"
      },
      {
        "label": "First days",
        "to": "/dashboard/manual?section=quick-start"
      },
      {
        "label": "Club identity",
        "to": "/dashboard/manual?section=club-identity"
      },
      {
        "label": "Emergency liquidation",
        "to": "/dashboard/manual?section=liquidation-deep"
      }
    ]
  },
  {
    "id": "customize-team-deep",
    "category": "Club Identity",
    "title": "Customize Team",
    "subtitle": "Branding, team colors, logo, base logo and jersey.",
    "overview": "Customize Team manages club name, primary/secondary colors, logo and home jersey configuration.",
    "facts": [
      {
        "label": "Logo types",
        "value": "JPG, PNG, WEBP"
      },
      {
        "label": "Logo max",
        "value": "0.5 MB"
      },
      {
        "label": "Jersey max",
        "value": "1 MB and 512 × 512 px"
      },
      {
        "label": "Logo bucket",
        "value": "club-logos"
      }
    ],
    "details": [
      "Uploaded logos are converted to PNG in-browser before storage.",
      "Removing a logo restores a generated shield-style base logo instead of leaving no logo.",
      "Team colors are validated as hex colors.",
      "Jersey config is stored in team_kits with name home.",
      "A jersey can be generic, from a generic pool, a remote image URL or an uploaded image."
    ],
    "tips": [
      "Use small clean logos because they appear in tiny UI areas."
    ],
    "relatedLinks": [
      {
        "label": "Customize Team",
        "to": "/dashboard/customize-team"
      }
    ]
  },
  {
    "id": "branding-locks",
    "category": "Club Identity",
    "title": "Branding Locks from Naming Rights",
    "subtitle": "Why users may not be able to edit a team name or logo.",
    "overview": "Sponsor naming-rights can temporarily lock branding fields and change the displayed club name.",
    "facts": [
      {
        "label": "Lock status source",
        "value": "club_branding_lock_status_v1"
      },
      {
        "label": "Possible fields",
        "value": "Name, colors and logo"
      },
      {
        "label": "Display names",
        "value": "Original, season and full display name"
      }
    ],
    "details": [
      "Customize Team reads the branding lock before allowing edits.",
      "locked_by_sponsor means the club identity is controlled by a sponsor deal.",
      "Standard sponsors normally do not rename the team.",
      "Naming-rights sponsors usually pay more but affect public identity.",
      "Display-name helpers should be used in rankings/profiles when sponsor names matter."
    ],
    "tips": [
      "Warn players before they sign naming-rights deals."
    ]
  },
  {
    "id": "team-profile-deep",
    "category": "Club Identity",
    "title": "Team Profile",
    "subtitle": "Public club page with identity, sponsors, roster and points.",
    "overview": "Team Profile lets users inspect another club or their own club from rankings, races and statistics.",
    "facts": [
      {
        "label": "Route",
        "value": "/dashboard/teams/:clubId"
      },
      {
        "label": "Shows",
        "value": "Logo, country, tier, division, sponsors, kit, roster, points and recent races"
      }
    ],
    "details": [
      "The page shows whether the club is user or AI controlled.",
      "It can show active sponsor count, monthly sponsor totals and main sponsor logo.",
      "It can show kit preview from team_kits or AI kit preview rows.",
      "It can show public roster and recent race results.",
      "It includes a report player/team button for moderation."
    ],
    "tips": [
      "Use Team Profile to study rivals before important races."
    ]
  },
  {
    "id": "overview-deep",
    "category": "Dashboard",
    "title": "Understanding the Overview Panels",
    "subtitle": "Read squad, financial and staff information without misinterpreting the numbers.",
    "overview": "The dashboard contains both quick figures and more detailed reports. Here is what each of the main panels tells you, and when it is worth opening another page.",
    "details": [
      "Squad Pulse is the detailed Premium squad summary. Fitness, Form, Morale and Readiness describe different aspects of the team's current state; they are not the same as a rider's long-term ability. The panel also counts Available Riders, Injured, Sick, Not Fully Fit and Expiring Contracts. A good team average can hide a rider who is unfit for the next race. Open Squad to check individual riders. Essential warnings remain available without this Premium summary.",
      "Finance Health: Balance is cash currently held by the club. Weekly Net compares operating income with operating expenses for the week. A negative net means expenses were higher than income in that period, even if your balance is still positive. In Income & Expenses you can switch between Week, Month and Season to see whether the problem is temporary or recurring.",
      "Sponsor Income, Recurring Policy Cost, Next Trip Forecast and Latest Major Transaction help explain the numbers. A forecast is an estimate, not money already paid. Open Finance for the complete transactions and repayment obligations; borrowed funds do not mean the club is earning a profit.",
      "Active Operations lists current jobs or running club processes. Follow the relevant row to find out what is happening. An empty list means no operation is shown there at the moment; it does not mean you have no contracts or race deadlines.",
      "Main Sponsor shows your current primary partnership. Use Finance to read the actual payment terms and objectives before deciding which races to target or whether to accept a different offer.",
      "Club Honours highlights up to five of your club's best historical results. Season Snapshot focuses on the current season. Free accounts can see core wins, podiums and Top 10 totals there; Premium provides more detailed season analytics. The full Statistics page is the place to investigate individual results.",
      "Staff Briefing Centre is separate from ordinary staff employment and Team Copilot. You can assign an eligible existing employee as a paid advisor. The current offer is 5 Coins for one in-game month per role; check the quote before confirming. This buys reports and interpretation, not better rider attributes, hidden information or extra race-engine bonuses. The employee still performs their normal job without advisory access.",
      "Choose an advisor according to what you need help with. Head Coach reviews training load and development; Sports Director reviews race scheduling and preparation; Team Doctor reviews health and recovery; Chief Mechanic reviews equipment and supplies; Scout reviews known scouting information and recruitment needs. Most role reports are weekly, while the medical review may occur at most once per real-life day.",
      "Advisory does not renew automatically. If an assigned role becomes vacant, unused paid time is preserved and resumes with an eligible replacement. Extending the entitlement is optional. You do not need to buy advisory again just because you hired a replacement."
    ],
    "tips": [
      "If your squad readiness looks good but your chosen leader is not fully fit, check that rider's profile before selecting the lineup.",
      "If your Balance is positive but Weekly Net stays negative, investigate wages and other recurring expenses before increasing the squad."
    ],
    "relatedLinks": [
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Open Staff",
        "to": "/dashboard/staff"
      },
      {
        "label": "Open Statistics",
        "to": "/dashboard/statistics"
      },
      {
        "label": "Open Premium Center",
        "to": "/dashboard/premium-center"
      }
    ]
  },
  {
    "id": "overview-race-world",
    "category": "Dashboard",
    "title": "Race Information and News on Overview",
    "subtitle": "Find your own races and follow the rest of the cycling world.",
    "overview": "The race panels answer different questions. One shows what your club has prepared, another shows what is coming up, and the world news lets you follow other teams.",
    "details": [
      "Next Team Race displays the next submitted race that has not started, for either the First Team or Developing Team. Open it for race information. If a race has been accepted but does not appear here, the Race Plan may not yet be submitted. Check Race Preparation instead of applying for the same race again.",
      "Last Team Race refers to the latest finished full race involving your club. A stage of an ongoing tour is not necessarily the latest completed full race. Open the race to review the available results and classifications.",
      "Upcoming Schedule lists the next five accepted races, deadlines and club milestones within the overview window. It can include camps and infrastructure events. For a longer planning horizon, use Calendar.",
      "This Day Races lists events taking place on the current game date, including races your own team has not entered. Use the listed time and race link to follow a competition.",
      "In a stage race, the rider who wins today's stage is not necessarily the leader of the general classification (GC). The stage result covers that day's racing; GC covers the overall competition. Open the full race results to see both.",
      "News Board contains in-game events, team news and world-peloton news. Select a row to read more or follow its related link. Cycling World News is a separate panel for real professional cycling headlines; those stories do not change your club's game results or schedule."
    ],
    "tips": [
      "If you cannot find a race in Next Team Race, compare its application and preparation status on Calendar and Race Preparation before reporting a missing race."
    ],
    "relatedLinks": [
      {
        "label": "Open Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Open Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Open Statistics",
        "to": "/dashboard/statistics"
      }
    ]
  },
  {
    "id": "notification-center-deep",
    "category": "Dashboard",
    "title": "Notification Center — Search, Read and Follow Actions",
    "subtitle": "Find relevant alerts and understand what marking a notification read actually does.",
    "overview": "The Notification Center separates unread alerts from previously opened or marked-read alerts. Use it to find the relevant game event and navigate to the correct task, not as a substitute for checking the task itself.",
    "facts": [
      {
        "label": "Views",
        "value": "Unread and Read"
      },
      {
        "label": "Pagination",
        "value": "10 items per page; current interface fetches up to 500 per view"
      },
      {
        "label": "Filters",
        "value": "Search and category; advisor-specific views where available"
      }
    ],
    "details": [
      "Open Notifications and choose Unread or Read. The list is paginated, so check other pages if the relevant item is not immediately visible. Search and filters operate on the loaded items; absence from the current view is not proof that no event occurred.",
      "Search by a meaningful phrase such as the race, rider, contract or warning. The current search also considers notification text, type, source, preference group and creation time. Clear the query and category if you cannot find an expected alert.",
      "Open the item to see its complete message, details and available action links. The interface marks opened alerts read when the appropriate action succeeds. Reading an alert is separate from changing the sporting or financial state it describes.",
      "Follow available links to Race Preparation, race details, Finance, Infrastructure, Transfers or rider profiles. Verify that the destination matches the event, stage or rider you intended. If an old alert points to a completed event, the original task may already be locked or finished.",
      "Mark All as Read clears unread status for the applicable view. It does not complete the underlying tasks. Review urgent alerts first, especially when returning after several game days away.",
      "Preferences and separate advisor notification settings can control displayed groups. The current implementation stores these settings locally in the browser; do not assume the same choices automatically appear on another device. Continue checking critical deadlines directly.",
      "If you suspect a missing notification, check the actual event state and whether a filter or preference hides it. For a reproducible discrepancy, report the alert type, related event, game date and what you expected to receive."
    ],
    "tips": [
      "Use a narrow search instead of marking every unread notification read at once.",
      "A read alert is not proof that its required action has been completed."
    ],
    "relatedLinks": [
      {
        "label": "Open Notifications",
        "to": "/dashboard/notifications"
      },
      {
        "label": "Open Preferences",
        "to": "/dashboard/preferences"
      },
      {
        "label": "Important notification examples",
        "to": "/dashboard/manual?section=notification-examples"
      },
      {
        "label": "Inbox",
        "to": "/dashboard/manual?section=inbox-deep"
      },
      {
        "label": "Game time",
        "to": "/dashboard/manual?section=game-time"
      }
    ]
  },
  {
    "id": "notification-examples",
    "category": "Dashboard",
    "title": "Important Notifications — How to Respond",
    "subtitle": "Recognize urgent warnings and identify the correct management action.",
    "overview": "Notifications can describe a deadline, warning, completed job, financial transaction or request for your decision. The correct response depends on the underlying event rather than the notification title alone.",
    "facts": [
      {
        "label": "High priority",
        "value": "Race deadlines, national duty, financial shortfalls, unavailable riders"
      },
      {
        "label": "Review soon",
        "value": "Contract decisions, sponsor objectives, movement windows, scout reports and completed jobs"
      }
    ],
    "details": [
      "Race application or Race Plan reminders: open the linked race, check the current registration or preparation status and submit the required action before the displayed deadline. An application, accepted entry and submitted plan are separate states.",
      "Stage Plan reminders: open the exact stage, check the saved lineup, roles, stock and readiness. Save the permitted edits before its lock. Fast Purchase can replenish missing supplies without saving the draft for you.",
      "Health or fatigue alerts: inspect the rider's current condition and availability, review workload and decide whether to rest or replace the rider. Do not ignore a genuine eligibility restriction just because a rider has strong attributes.",
      "National invitations and duty: check the response deadline, competition and potential club-race conflicts. Accept or decline through the specified action; the decision can affect participation, availability and morale.",
      "Emergency debt or tax alerts: open Finance and the emergency debt summary. Identify the actual transaction, repayment date and mandatory obligations. A rescue credit is not profit or additional discretionary budget.",
      "Contract, transfer and scouting alerts: check the current offer, expiry, report and relevant costs. Do not confuse an offer or completed scout report with a signed rider contract.",
      "Developing Team and Youth Academy notices: check the access or renewal status, Coin requirements and any movement or graduation deadlines. Do not assume a reminder itself extends access or reserves a senior roster place.",
      "Infrastructure and equipment completion notices: verify that the facility level, delivery or repair is actually complete and the item is available before assigning it to an event.",
      "Sponsor objective notifications: check the required result, relevant event, achieved status and actual payout. Use the linked calendar or race when planning an objective; only received money is available to spend.",
      "An administrator's bug-resolution message belongs in Inbox. Test the reported issue and provide the requested feedback there rather than treating a system alert as a confirmation of the fix."
    ],
    "tips": [
      "Read the date, event and requested action before clicking through.",
      "When an alert and the linked page disagree, capture both for support."
    ],
    "relatedLinks": [
      {
        "label": "Open Notifications",
        "to": "/dashboard/notifications"
      },
      {
        "label": "Race preparation",
        "to": "/dashboard/manual?section=race-preparation"
      },
      {
        "label": "Emergency loans",
        "to": "/dashboard/manual?section=liquidation-deep"
      },
      {
        "label": "National competitions",
        "to": "/dashboard/manual?section=national-ranking-championships"
      },
      {
        "label": "Sponsor objectives",
        "to": "/dashboard/manual?section=sponsor-objectives-deep"
      },
      {
        "label": "Support",
        "to": "/dashboard/manual?section=contact-forum-support"
      }
    ]
  },
  {
    "id": "inbox-deep",
    "category": "Dashboard",
    "title": "Inbox — Messages and Bug-Resolution Feedback",
    "subtitle": "Read conversations, reply where permitted and confirm whether a reported issue is fixed.",
    "overview": "Inbox is the private conversation area. Direct messages and administrator conversations have their own reply permissions. A bug-resolution message can include a dedicated feedback action connected to the original report.",
    "facts": [
      {
        "label": "Conversation types",
        "value": "Direct and administrator direct"
      },
      {
        "label": "Read status",
        "value": "Opening a thread marks it read"
      },
      {
        "label": "Resolution feedback",
        "value": "Issue fixed closes the report; Issue still exists reopens it"
      }
    ],
    "details": [
      "Open Inbox and choose a conversation. The thread list shows the display name, subject, latest message preview, last activity and unread count. Search by a relevant name, subject or preview text.",
      "Read the conversation and check whether replies are enabled. Use the existing thread when replying. Opening a direct-message action for a contact with an existing thread can reuse that conversation.",
      "An administrator may send an in-game message with the subject Bug report resolved, followed by the affected page. This is a proposed resolution awaiting your feedback, not necessarily a final confirmation from you. Previously archived administrator conversations can be reopened for delivery.",
      "Test the original issue again in the relevant page. If the problem no longer occurs, choose Issue fixed. The feedback action records your confirmation and changes the report to Closed.",
      "If the problem still occurs, choose Issue still exists, describe what remains wrong and use Send reply and reopen report. The description must contain 1–4000 characters. Include the current game date and reproduction steps where helpful. This reopens the original report for investigation rather than requiring a duplicate report.",
      "The feedback is recorded against that resolution message. Once submitted, the same feedback action cannot be changed through repeated clicks. A reopened report can receive another resolution message after further work, with a new opportunity to confirm the result.",
      "If the feedback controls fail to load or submission returns an error, refresh and check whether the response was actually recorded. If necessary, contact support with the original report context. Do not claim a fix you have not tested."
    ],
    "tips": [
      "Use the dedicated feedback buttons when they are present, rather than only sending an ordinary reply.",
      "Keep the discussion factual and avoid sharing personal or payment credentials."
    ],
    "relatedLinks": [
      {
        "label": "Open Inbox",
        "to": "/dashboard/inbox"
      },
      {
        "label": "Reporting an issue",
        "to": "/dashboard/manual?section=contact-forum-support"
      },
      {
        "label": "Notifications",
        "to": "/dashboard/manual?section=notification-center-deep"
      }
    ]
  },
  {
    "id": "top-menu",
    "category": "Dashboard",
    "title": "Header and Profile Menu",
    "subtitle": "Find account settings, messages, Coins and help.",
    "overview": "The header shows your club and manager identity, account status, Coin balance and notifications. Use the profile menu to reach account tools that are separate from everyday club management.",
    "details": [
      "Open Notifications from the header to read game warnings and events. Open Inbox for conversations. An unread counter is a reminder to check the messages; it is not a count of tasks you must complete.",
      "My Profile is for your personal game account settings. Customize Team is for your club name, colours, logo and jersey. Changing your account username does not rename your team.",
      "Preferences contains your available game and notification settings. Review those settings if you want to change which notices you receive.",
      "The account badge and Coin balance are separate from the club's cash shown in Finance. Pro Packages shows available account offers and their current prices. Invite Friends is the referral area. Some account options are unavailable while using a temporary guest account.",
      "Help gives access to the full Manual and the existing tutorials. Use Forum or Contact Us for questions and support. Sign Out ends the session but does not stop the game's calendar or your club's ongoing commitments."
    ],
    "relatedLinks": [
      {
        "label": "Open Notifications",
        "to": "/dashboard/notifications"
      },
      {
        "label": "Open Inbox",
        "to": "/dashboard/inbox"
      },
      {
        "label": "Open Preferences",
        "to": "/dashboard/preferences"
      },
      {
        "label": "Open Help",
        "to": "/dashboard/help"
      },
      {
        "label": "Open Pro Packages",
        "to": "/dashboard/pro"
      }
    ]
  },
  {
    "id": "first-squad-deep",
    "category": "Riders",
    "title": "Building a Balanced First Squad",
    "subtitle": "Choose a roster that can handle different races and overlapping commitments.",
    "overview": "A good squad is more than a collection of riders with high Overall ratings. You need riders who can pursue results, others who can support them, and enough depth to cover the calendar when someone needs rest.",
    "details": [
      "Look at your preferred races first. A team focusing on flat one-day races needs different strengths from a team aiming for mountain stage races. It is reasonable to specialize early rather than pay for a roster that can win every type of event.",
      "Keep support riders as well as leaders. A rider with good Flat, Endurance and Teamwork may be useful for controlling pace or protecting a sprinter even if they rarely win. In a mountain race, support riders should be able to stay with the leader long enough to help.",
      "Role in the roster describes the rider's current assigned type. It is not a permanent guarantee of their best use in every race. Stage Plans allow you to assign duties for the specific stage; read the race-tactics and role guides before setting them.",
      "Do not fill every one of the 18 roster places simply because they are available. Each additional rider creates a wage commitment. However, a squad with too few suitable riders may struggle when races overlap or several riders are injured, sick or tired.",
      "Before signing or promoting a rider, check capacity, the rider's existing commitments and the financial cost. Keep an eye on contract expiry so you do not lose an important specialist without a replacement plan.",
      "Example: a team with two strong sprinters but no useful flat-road support may benefit more from an affordable helper than from signing a third expensive sprinter. A team that rarely enters sprint races might instead invest in a climber."
    ],
    "tips": [
      "Set your race programme to suit the riders and budget you have. You can build toward a different type of team over several seasons."
    ],
    "relatedLinks": [
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Open Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Rider contracts",
        "to": "/dashboard/manual?section=contracts-renewals-release"
      },
      {
        "label": "Stage roles",
        "to": "/dashboard/manual?section=stage-roles-deep"
      }
    ]
  },
  {
    "id": "rider-skills-deep",
    "category": "Riders",
    "title": "The Nine Rider Attributes Explained",
    "subtitle": "Understand what each skill contributes and which riders suit a race.",
    "overview": "Attributes describe a rider's underlying abilities. Higher values generally indicate greater ability in that area, but a skill is only useful if the race situation calls for it. No single attribute guarantees a result.",
    "details": [
      "Sprint (SP): the ability to produce a fast finishing effort. Useful for bunch finishes and intermediate sprint contests. A strong sprinter still needs enough energy and must reach the finish in a competitive group.",
      "Climbing (CL): the ability to ride uphill. Look for this in riders targeting steep hills, mountain finishes or mountain points. Long climbs also make Endurance and Resistance important.",
      "Time Trial (TT): the ability to sustain a fast individual effort against the clock. It matters in time trials, where riders cannot rely on ordinary bunch tactics in the same way as a road race. Consider the route: a hilly time trial also calls for Climbing.",
      "Flat (FL): the ability to ride effectively on flat roads. It is useful for maintaining speed, chasing, supporting a sprinter and riding in flat breakaways. Flat ability is not the same as the short burst of speed represented by Sprint.",
      "Endurance (EN): the ability to cope with long efforts and race distances. A rider with good Endurance may be better suited to long one-day races and demanding stages than a rider who is strong only in short efforts.",
      "Recovery (RC): the ability to recover from accumulated workload. It is particularly useful in multi-stage races, where riders must perform again the following day. It does not mean you can ignore rest or medical problems.",
      "Resistance: the ability to cope with demanding efforts and fatigue during racing. It is useful when the race is hard for a sustained period, or when repeated changes of pace place riders under pressure. Think of Endurance as coping with the length of the effort and Resistance as coping with its intensity; the two work together.",
      "Race IQ: tactical awareness and decision-making ability during racing. It is useful in changing race situations. A high Race IQ does not replace sensible instructions from the manager or the physical ability to carry them out.",
      "Teamwork: ability to contribute to coordinated team work and support other riders. Consider it when choosing helpers, riders to protect a leader or riders working toward a common objective. A support rider should also have the physical skills to keep up with the group.",
      "Example: imagine a rider with Sprint 86, Climbing 42 and Overall 73, and another with Sprint 65, Climbing 75 and Overall 78. On a suitable flat sprint stage, the first rider may be a better finishing option despite the lower Overall. On a mountain stage, the second rider may be more useful. These are illustrative values, not victory thresholds."
    ],
    "tips": [
      "Look at the route, stage distance, finish, current rider condition and intended race duty together. Do not rank all riders using a single number."
    ],
    "relatedLinks": [
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Rider condition and Overall",
        "to": "/dashboard/manual?section=rider-profile-skills"
      },
      {
        "label": "Stage roles",
        "to": "/dashboard/manual?section=stage-roles-deep"
      },
      {
        "label": "Stage terrain and points",
        "to": "/dashboard/manual?section=stage-terrain-points"
      }
    ]
  },
  {
    "id": "rider-profile-deep",
    "category": "Riders",
    "title": "Using the Rider Profile and Compare",
    "subtitle": "Find individual skills, health, contracts, training and career information.",
    "overview": "Select a rider from Squad to open their profile. Your own riders have management controls that are not available when you inspect a rider from another club.",
    "details": [
      "Overview contains the rider's basic information, Form & Status, season information and Skill Attributes. Choose Basic view for the numbers or Modern view for a graphical presentation of the same attributes. Look for visible changes beside a skill when reviewing development.",
      "Availability & Medical explains the rider's current health situation and whether they can be selected. If a medical case exists, check the stage of recovery and expected recovery information rather than relying only on the short label in Squad.",
      "Contract contains the rider's agreement and available renewal, transfer or release actions. Read the wage and contract end before opening negotiations. Training lets you inspect and manage the rider's current training information.",
      "Performance is the Premium analysis tab. It provides more detailed performance and development information, including skill progression when available. It is a way to investigate trends, not a requirement for using the ordinary rider profile or managing training.",
      "Compare lets you put riders side by side. Green marks the higher attribute value and red the lower one. For a mountain race, focus on the climbing-related values; for a sprint finish, compare sprint-related strengths. Then return to their condition and eligibility before choosing.",
      "History shows career information such as clubs, seasons and points, with career honours where available. When reviewing a rider's results, remember that a helper may have contributed to a teammate's win rather than finishing near the front.",
      "The physique and power display, when available, shows height, weight, estimated FTP, watts per kilogram and short-effort power. FTP is a sustained power estimate; watts per kilogram expresses power relative to body weight. These figures are derived from existing visible attributes and physique data. They are illustrative, not measured race telemetry or extra inputs that improve a rider's race performance.",
      "An external rider's profile may hide attributes or show estimated ranges after scouting. Missing values are unknown, not zero. Where Compare is available for a scouted rider, it must respect that uncertainty; do not treat an estimated range as a confirmed exact skill."
    ],
    "tips": [
      "Compare is particularly useful when two riders have similar Overall but different strengths. Use the actual race route to decide which difference matters."
    ],
    "relatedLinks": [
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Open Scouting",
        "to": "/dashboard/scouting"
      },
      {
        "label": "Rider attributes",
        "to": "/dashboard/manual?section=rider-skills-deep"
      },
      {
        "label": "Rider contracts",
        "to": "/dashboard/manual?section=contracts-renewals-release"
      }
    ]
  },
  {
    "id": "fitness-health-deep",
    "category": "Riders",
    "title": "Fitness, Fatigue, Rest and Medical Recovery",
    "subtitle": "Understand workload, health restrictions and how to get riders ready to race.",
    "overview": "Fatigue is accumulated tiredness, not a rider's long-term ability. Training, racing and repeated demanding days create workload; recovery reduces it. Health restrictions are a separate issue and can affect selection even when the fatigue score looks manageable.",
    "facts": [
      {
        "label": "Fatigue scale",
        "value": "0–100; higher means more tired"
      },
      {
        "label": "Health labels",
        "value": "Fit, Not fully fit, Injured, Sick"
      }
    ],
    "details": [
      "Read fatigue in Form & Development or the individual Rider Profile. Fresh means relatively little accumulated fatigue; Normal means a moderate level; Tired, Very Tired and Exhausted indicate increasing workload. Do not confuse a high fatigue value with a high skill value.",
      "Fatigue changes as the game processes activities and recovery. Rest, the Recovery attribute and support can help riders recover; racing, travel and hard training may add workload. Riders do not all recover at the same speed. Compare fatigue before and after a completed game day or stage, not immediately after saving a plan.",
      "High fatigue can reduce effective performance and make repeated heavy days a poor development choice. It can also increase overload risk. If your rider is Exhausted, consider resting them or using another rider before committing to a new race. High fatigue by itself is not the same as an injury or automatic exclusion from race selection.",
      "Fit means there is no current medical restriction of that type. Not fully fit means the rider has not fully recovered and may remain selectable. Injured or Sick riders can be unavailable. Open Availability & Medical and check Selection, expected recovery and current medical case before planning a race.",
      "A medical case can have an active unavailable phase and a later recovering phase. Being allowed to return to racing is not the same as being back at full fitness. A recovering rider may still have reduced sharpness or readiness. Do not force them back into Hard training just because selection is available.",
      "Crashes do not always cause lasting injuries. Minor and moderate race injuries can leave a rider selectable but Not fully fit, with ongoing recovery effects. Major injuries can force abandonment and block subsequent participation until the rider recovers. Check the recorded case rather than guessing from the replay alone.",
      "Team Doctor and Physio help with medical care and recovery, while Nutritionist supports recovery and fitness consistency. They can improve support but cannot guarantee that illness or injury will never happen.",
      "When a race finishes, review riders' updated condition before the next stage or event. For a stage race, a rider may have accumulated fatigue even after overnight recovery. Adjust future tactics or select a different rider for the next event when the rules allow it.",
      "Example: your best climber is Very Tired after a stage race and has an important mountain event soon. A rest day or recovery plan may offer more immediate value than another hard climbing session. If the rider has a medical restriction, follow that restriction first."
    ],
    "tips": [
      "Choose Day Off or Recovery focus when a rider needs rest. If you select Recovery intensity with another focus, check the actual processed activity; do not assume the selected intensity alone guarantees rest. Reassess the rider's health and fatigue before returning to demanding training."
    ],
    "relatedLinks": [
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Open Training",
        "to": "/dashboard/training"
      },
      {
        "label": "Training Focus, Intensity and Rest Days",
        "to": "/dashboard/manual?section=training-focus-intensity"
      },
      {
        "label": "Race Sharpness",
        "to": "/dashboard/manual?section=race-sharpness-deep"
      }
    ]
  },
  {
    "id": "race-sharpness-deep",
    "category": "Riders",
    "title": "Race Sharpness — Racing Rhythm and Freshness",
    "subtitle": "Keep riders race-ready without overloading their schedule.",
    "overview": "Race Sharpness describes how accustomed a rider is to racing. It is different from permanent attributes, health and fatigue. A rider can be well rested but short of racing rhythm, or race regularly and still be too tired for the next event.",
    "details": [
      "Useful race participation helps maintain competitive rhythm. A long period without racing, or time away because of a medical problem, can leave a rider less sharp. Check the rider's Race Sharpness display where available rather than judging by the last result alone.",
      "Fatigue measures the workload a rider is carrying. Sharpness does not cancel that workload. A rider who has raced several times recently may have good rhythm but need rest before the next target.",
      "Use the calendar to plan opportunities to race before important events, with enough recovery time in between. A smaller race may be useful preparation when the route and timing suit the rider, but entering every possible race is not necessary.",
      "If a rider is recovering from an injury or illness, health and safe availability come first. Rebuild race rhythm when the rider is eligible and in a suitable condition.",
      "Example: two riders have similar skills. One has been away from racing and is fresh; the other has good Race Sharpness but is Exhausted. Neither value alone settles the decision. Consider the upcoming route, their health and how much recovery time remains."
    ],
    "relatedLinks": [
      {
        "label": "Fitness, fatigue and medical recovery",
        "to": "/dashboard/manual?section=fitness-health-deep"
      },
      {
        "label": "Rider development",
        "to": "/dashboard/manual?section=rider-development-potential"
      },
      {
        "label": "Open Calendar",
        "to": "/dashboard/calendar"
      }
    ]
  },
  {
    "id": "contracts-renewals-release",
    "category": "Riders",
    "title": "Rider Contracts, Renewal, Transfer Listing and Release",
    "subtitle": "Retain useful riders while controlling future wage commitments.",
    "overview": "An owned rider's profile provides the existing contract and available actions. Renewal, transfer listing and release are different decisions; choose the one that matches your plan.",
    "facts": [
      {
        "label": "Review",
        "value": "Weekly salary, contract expiry, remaining time and renewal terms"
      },
      {
        "label": "Before release",
        "value": "Open the release preview and check consequences"
      }
    ],
    "details": [
      "Open the owned Rider Profile and review the existing weekly salary, contract expiry and remaining time. Identify riders you want to keep before the contract expires; use the displayed eligibility and renewal availability.",
      "Use New Contract where available to open renewal negotiations. Review the proposed salary, contract duration, start date and any feedback. The renewal flow is separate from buying a rider from another club, so do not assume all transfer-contract reference amounts apply.",
      "Consider whether the rider will still fit your race programme throughout the new term. A longer contract may provide continuity but creates a longer salary commitment; a shorter contract can preserve flexibility. Compare the projected expense with existing wages and expected income.",
      "If you prefer to sell a rider, use the transfer-list action and review offers. The rider is not automatically sold when listed. Cancel an active listing when permitted if you decide to keep the rider.",
      "Release is different from selling or waiting for expiry. Open the release preview and check the financial and roster consequences before confirming. Do not assume that ending a contract early is free or produces transfer income.",
      "After renewal, release or sale, confirm the resulting status on the owned profile, Squad and Finance pages. Check that the intended roster remains viable for upcoming races."
    ],
    "tips": [
      "Review upcoming expiries in advance rather than renewing all riders automatically.",
      "Use the actual release and renewal information displayed by the game; do not estimate cancellation costs from the salary alone."
    ],
    "relatedLinks": [
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Selling a rider",
        "to": "/dashboard/manual?section=transfer-list-deep"
      },
      {
        "label": "Rider development",
        "to": "/dashboard/manual?section=rider-development-potential"
      }
    ]
  },
  {
    "id": "developing-team-deep",
    "category": "Riders",
    "title": "Developing Team — Roster, Movement and Racing",
    "subtitle": "Manage younger riders, plan their next step and avoid missing an age-limit deadline.",
    "overview": "Use the Developing Team to prepare younger riders for a useful future role. A good development plan includes racing, training, recovery and a realistic date for joining the First Squad. The right moment to move a rider depends on readiness and available roster space.",
    "facts": [
      {
        "label": "Movement windows",
        "value": "1–14 January, April, July and October (in-game)"
      },
      {
        "label": "First Squad capacity",
        "value": "18 riders"
      },
      {
        "label": "Developing Team capacity",
        "value": "10 riders"
      },
      {
        "label": "Age-out",
        "value": "24th birthday; move by the end of the required movement window"
      }
    ],
    "details": [
      "Open Squad, then Developing Team. The roster shows your riders and Current Competition. Open individual profiles to review their attributes, health, fatigue, contracts and development. The season charts and consolidated health report provide additional Premium analysis where available.",
      "Riders can move in either direction between your First Squad and Developing Team only during the normal in-game movement windows: 1–14 January, April, July and October. Check the current or next window displayed on the page rather than using the real-life calendar.",
      "To promote a rider, choose Move to First Squad from the Developing Team roster when the window is open. The First Squad must have a free place. For a move in the other direction, use the relevant action in the First Squad. The rider remains within your club structure; this is not a purchase or sale on the transfer market.",
      "To join the Developing Team, the rider must be aged 23 or younger and there must be a free place. The game also checks their Overall against a permitted development-team strength limit based on the First Squad. A young rider can therefore be too strong for the U23 squad even when they meet the age requirement.",
      "Promote a rider when their current ability and condition fit a meaningful senior role. A high Potential label by itself is not a reason to promote early. If the First Squad already has several specialists competing for the same races, the younger rider may benefit more from regular U23 participation until the next movement window.",
      "An age warning is particularly important. When a rider turns 24, they must leave the Developing Team by the end of the required movement window. If their birthday falls inside a movement window, that window is the deadline. Otherwise the next window is the deadline. After that, the rider is no longer eligible for Developing Team races.",
      "Example: a rider turns 24 on 20 February. Their required movement window is 1–14 April. Plan a senior roster place before that window closes. A rider who turns 24 on 5 April has until 14 April. Missing the deadline does not create an extra First Squad slot or an automatic promotion.",
      "Age eligibility is only one part of race selection. Check the relevant race's requirements, accepted entries, preparation deadlines, rider health and existing commitments. Develop riders in races that suit their abilities instead of trying to enter every event. The paid-season grace period does not permit new race preparation when ordinary U23 management is restricted.",
      "Choose training and racing together. Use the U23 scope in Regular Training for development-team plans. An eligible U23 Head Coach can support the team, subject to staff and infrastructure requirements; automatic training management has its own Premium and staffing conditions. Youth Academy is a separate programme, not another name for the Developing Team.",
      "At the end of each season, review upcoming birthdays, senior roster space, contracts, finances and renewal status. If the U23 service is not renewed, remaining riders are released into Free Agents at rollover. Move riders you want to retain during an available movement window before closure, rather than expecting to recover them later."
    ],
    "tips": [
      "Keep at least one senior roster place available when an age-out deadline is approaching.",
      "Use the next movement-window label and the rider's birthday to plan ahead. Never leave a necessary movement until the last day."
    ],
    "relatedLinks": [
      {
        "label": "Open Developing Team",
        "to": "/dashboard/developing-team"
      },
      {
        "label": "Open Squad",
        "to": "/dashboard/squad"
      },
      {
        "label": "Open Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Developing Team activation and renewal",
        "to": "/dashboard/manual?section=developing-team"
      },
      {
        "label": "Regular Training",
        "to": "/dashboard/manual?section=regular-training-deep"
      },
      {
        "label": "Youth Academy",
        "to": "/dashboard/manual?section=youth-academy"
      }
    ]
  },
  {
    "id": "staff-roles-deep",
    "category": "Riders",
    "title": "Staff Roles and Attributes",
    "subtitle": "Compare specialist skills rather than a single overall number.",
    "overview": "The attributes relevant to each job are different. Read the role-specific information on Staff before choosing between candidates.",
    "details": [
      "Head Coach: Training supports session quality and focus precision; Recovery Planning supports load management; Youth Development supports younger riders. Experience and Leadership help consistency and coordination.",
      "Trainer: Daily Training improves session delivery; Training Efficiency supports workload handling; Potential Growth supports long-term rider progression. Trainers contribute alongside the Head Coach.",
      "Team Doctor: Recovery and Prevention support health and recovery; Diagnosis and Experience support medical cases. Leadership helps coordinate medical support.",
      "Physio: Rehabilitation and Recovery Speed support return to fitness; Experience helps with rehabilitation cases. Medical contributions combine rather than replacing the need for rest.",
      "Nutritionist: Nutrition Planning and Recovery Support improve medical support and fitness consistency. Race preparation can also benefit from feeding, hydration and post-stage recovery support.",
      "Mechanic: Setup improves equipment configuration; Reliability reduces wear and mechanical risk. Experience supports technical work; workshop development matters for maintenance support.",
      "Sport Director: Tactics supports race-plan quality; Organization supports execution; Motivation and Leadership support teamwork. Selected available directors can contribute capped Race Support, not guaranteed wins.",
      "Scout / Analyst: Evaluation and Accuracy improve reports and confidence; Network supports discovery coverage. Prospect Sense and Communication provide supporting value.",
      "U23 Head Coach: Youth Training, Training Efficiency and Youth Development support developing riders. Experience and Leadership help consistency and readiness.",
      "Youth Academy Director: Expertise, Leadership, Efficiency and Experience support programme decisions, spending and delegated recruitment.",
      "U16 Head Coach: Expertise supports training; Efficiency supports workload; Potential supports development decisions; Leadership supports race selection.",
      "Youth Scout: Expertise and Efficiency support assessment quality; Experience supports discovery; Potential supports talent recognition. Scouting quality does not change a prospect's hidden Potential.",
      "Loyalty and other secondary attributes contribute differently by role. Compare the skills that affect the job you need rather than assuming every attribute has equal weight."
    ]
  },
  {
    "id": "staff-capacity-deep",
    "category": "Riders",
    "title": "Staff Capacity and Hiring Requirements",
    "subtitle": "Understand locked roles and available slots.",
    "overview": "The live role-capacity display determines whether another employee can be hired. A visible candidate is not proof of eligibility.",
    "details": [
      "Club House development unlocks coaching and Sport Director positions. Training Center development can increase Trainer capacity and support coaching effectiveness.",
      "Medical Center development supports doctors, physios and nutritionists; Mechanics Workshop supports mechanics; Scouting Office supports scouts.",
      "The U23 Head Coach requires paid Premium, an active Developing Team and the relevant youth infrastructure requirement.",
      "The U16 academy roles require paid Premium and active seasonal Academy access. The Director and U16 Head Coach are included on initial activation; the Youth Scout is optional. Initial Academy activation has no infrastructure dependency.",
      "If the role is full, check the next facility requirement displayed by Staff. If eligibility is unknown, do not assume that hiring will work.",
      "Only upgrade infrastructure when the extra capacity or facility benefits justify the investment and the resulting salary commitments."
    ]
  },
  {
    "id": "staff-courses-deep",
    "category": "Riders",
    "title": "Staff Courses and Career Development",
    "subtitle": "Invest in useful specialist skills without disrupting operations.",
    "overview": "Courses cost cash and take in-game days. Choose a course for a specific weakness and check the employee's availability before starting.",
    "details": [
      "Open the employee's course options and review the target attributes, price, duration and completion date before confirming.",
      "For example, the Head Coach's Recovery Planning Seminar targets workload management, whereas the Youth Development Programme targets work with younger riders. Choose the course that matches your squad's needs.",
      "A course can reduce or pause an employee's normal contribution. Avoid sending essential staff away when you need them for a race, camp or important training period.",
      "After starting, check the active course status and completion date. Recent completed courses show recorded attribute gains; use those results rather than assuming a fixed gain.",
      "Invest first in employees you expect to retain. Compare their contract situation and the club's cash reserve before spending on long courses."
    ]
  },
  {
    "id": "regular-training-deep",
    "category": "Training",
    "title": "Regular Training — Defaults, Overrides and Head Coach",
    "subtitle": "Set a daily training plan manually or let an eligible coach manage it.",
    "overview": "Regular Training lets you choose a Focus and Intensity for your riders. A saved plan controls what happens when the rider is free to train. It is not a request to train on top of a race or an active camp.",
    "details": [
      "Open Training, then Regular Training. Under Team Defaults, choose the team, Focus and Intensity. Enable Auto-apply when rider is free if you want this plan to run automatically on eligible days, then select Save Team Default. A draft is not an active saved plan.",
      "Rider Overrides let you give a particular rider a different plan. For example, you can leave most riders on General while setting a sprinter to Sprint and giving a tired leader Day Off. When managing manually, Save Override or Create Override saves an individual plan that takes priority over the team default until you change or clear it.",
      "Read Effective today before changing a plan. Team default means the rider follows the shared plan, Persistent override means an individual plan is saved, and No plan means there is no effective plan displayed. If a plan is marked Manual only, do not assume it will run automatically when the rider is free.",
      "Head Coach Training Automation is optional and requires Premium and an eligible Head Coach (or U23 Head Coach for the relevant team). Once enabled, the coach prepares a rolling three-day plan. Only today's effective decision is shown; the plan is recalculated as the game moves forward and the rider's condition and commitments change.",
      "You remain in control. For a coach-managed rider, Save Today Override changes the current game day only. The coach resumes the next game day. Clear Today Override restores the coach's current plan. If you disable automation, the saved Team Defaults and persistent overrides apply again.",
      "Coach skills affect the quality of decisions: Training supports focus selection and session quality; Recovery Planning helps balance workload and rest; Youth Development helps with younger riders. Experience and Leadership also help planning. A coach who is unavailable because of another assignment or course may provide less support, and manual fallback can apply.",
      "Races, active camps, existing daily activity and medical restrictions take priority. Injured or sick riders may be unable to train, and a Hard plan can be reduced if a rider is Not fully fit. A saved setting therefore does not guarantee that the exact session will be completed.",
      "Manual training does not require Premium. Hiring a Head Coach and activating automated planning are separate decisions. Paid Staff Advisory is also separate from these training controls."
    ],
    "tips": [
      "Check that the settings are saved, then look at Effective today and the rider's activity after processing. If the race calendar changes, review the plan before the next game day."
    ],
    "relatedLinks": [
      {
        "label": "Open Regular Training",
        "to": "/dashboard/training"
      },
      {
        "label": "Open Staff",
        "to": "/dashboard/staff"
      },
      {
        "label": "Training focus and intensity",
        "to": "/dashboard/manual?section=training-focus-intensity"
      },
      {
        "label": "Fatigue and recovery",
        "to": "/dashboard/manual?section=fitness-health-deep"
      }
    ]
  },
  {
    "id": "training-focus-intensity",
    "category": "Training",
    "title": "Training Focus, Intensity and Rest Days",
    "subtitle": "Choose what to work on and how demanding the session should be.",
    "overview": "Focus describes the purpose of the session. Intensity describes how demanding it is. Choose the focus according to the rider's development needs, and the intensity according to their current condition and next race.",
    "details": [
      "General spreads development across the nine rider attributes. It is a useful starting point for riders who need broad development or for a squad whose future roles are not yet clear. It does not concentrate gains in one specialist skill.",
      "Sprint prioritizes Sprint, with related work in Flat, Endurance and other skills. Use it for riders you intend to develop for sprint finishes; balance it with broader work if they also need to handle demanding routes.",
      "Climbing prioritizes Climbing, with supporting development in Endurance, Recovery and Resistance. It suits riders targeting hills and mountains. A climber still needs to arrive fresh for important climbs.",
      "Flat concentrates on flat-road ability and supports skills such as Sprint and Endurance. Consider it for flat-race specialists, helpers and riders expected to work on the front.",
      "Time Trial prioritizes Time Trial, supported by Endurance and Resistance. It is useful when developing a rider for efforts against the clock. It does not replace climbing preparation for a hilly time trial.",
      "Endurance is intended for riders preparing for long stages and sustained efforts. Check recorded development to see whether the session is concentrating gains in Endurance; specialist gain allocation may depend on the training version in use.",
      "Resistance is intended for riders who need to sustain demanding efforts. Check recorded development rather than assuming every session increases Resistance more than other skills.",
      "Race IQ targets tactical awareness. Consider it for riders who must respond to changing race situations, and check their recorded skill progress over time.",
      "Teamwork targets coordinated riding. It is a useful focus for helpers working toward a shared team objective; check actual recorded development for the distribution of gains.",
      "Recovery focus is for reducing workload and allowing fatigue recovery, not for earning skill gains. Day Off is a full rest choice: it produces no skill development or training staff boost and gives the rider a chance to recover.",
      "Light is a less demanding skill-building session. It can suit riders returning to normal training or preparing for an approaching race, provided they are healthy enough to train. Normal is a reasonable starting intensity for ordinary development when the rider has enough time to recover. Hard can produce more development but creates more workload and greater risk; reserve it for suitable riders with room for recovery.",
      "Recovery intensity is intended to make a session restorative rather than a skill-building workout, even when another focus such as Sprint is selected. Until the corrected training behavior is confirmed in the live game, choose Day Off or Recovery focus when rest is essential and check the recorded activity after processing.",
      "Plan the next several game days, not only today. A healthy rider with no immediate races may have room for a demanding session. A Very Tired rider with a race approaching should usually recover first. Compare their actual condition again after daily processing.",
      "Example: a sprinter with no races for several days might use Sprint training while a climber who has just finished a tour takes Day Off. You can use different plans on the same day instead of forcing the entire squad to train equally."
    ],
    "tips": [
      "Training gains accumulate over time. Do not increase intensity solely because the visible attributes have not changed after a session."
    ],
    "relatedLinks": [
      {
        "label": "Open Training",
        "to": "/dashboard/training"
      },
      {
        "label": "The nine attributes",
        "to": "/dashboard/manual?section=rider-skills-deep"
      },
      {
        "label": "How skill progress becomes visible",
        "to": "/dashboard/manual?section=rider-development-monitoring"
      },
      {
        "label": "Fitness, fatigue and health",
        "to": "/dashboard/manual?section=fitness-health-deep"
      }
    ]
  },
  {
    "id": "training-camps-deep",
    "category": "Training",
    "title": "Training Camps — Choosing and Booking a Camp",
    "subtitle": "Decide whether a camp is worth the cost and fits your racing calendar.",
    "overview": "A Training Camp is a planned block of focused work away from the normal daily programme. It can support development, but it costs money and occupies riders and staff. Book a camp for a specific purpose rather than simply choosing the highest-rated location.",
    "details": [
      "Open Training, then Training Camps. Filter by region, camp type and cost. The available types are General, Sprint, Climbing, Flat and Time Trial. Choose one that matches the riders you want to develop or the races you are preparing for.",
      "Read the location information: terrain, altitude, quality, recovery conditions and preferred or risky periods can affect suitability. Preferred periods may offer better conditions; risky weather may reduce gains or increase missed sessions. Closed periods cannot be booked.",
      "Choose a start date and duration. The earliest start is normally the next in-game day, not today or a past day. Review Calendar and existing camps first. Camps may overlap for different riders, but a rider already booked into an overlapping camp cannot be selected for another one.",
      "Select at least five riders. Pick riders who will benefit from that camp and check their upcoming race commitments. An injured rider may be allowed to attend but cannot train until recovered, so consider whether using a place on that rider is worthwhile.",
      "Staff are optional. An available coach or other eligible staff member can provide support, but each selected staff member is charged like a rider. A staff member on a course or assigned to an overlapping camp may not be available. Check what support you actually need rather than automatically taking everybody.",
      "Review Quote & Booking before confirming. The total includes travel, accommodation, camp fee and logistics, and depends on the number of charged participants. Consider the per-person cost alongside the full cost. Keep enough cash for wages, races and other expenses after paying.",
      "Review weather warnings and booking validation. A high-quality location does not guarantee perfect sessions every day. Do not schedule a hard camp immediately before an important race unless there is enough time for recovery.",
      "Cancellation may give only a partial refund or no refund when close to the start. Confirm the current cancellation conditions before cancelling. Once booked, use Current / Planned Training Camp to track the reservation.",
      "Example: a modest climbing camp for several promising climbers may offer more value than an expensive general camp for a squad that is already racing frequently. If your budget is limited or the calendar is crowded, staying with Regular Training is a valid choice."
    ],
    "tips": [
      "Check the full quote and race calendar before booking; leave recovery time after the camp."
    ],
    "relatedLinks": [
      {
        "label": "Open Training Camps",
        "to": "/dashboard/training?tab=camps"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Open Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Current Training Camp",
        "to": "/dashboard/manual?section=current-camp-deep"
      }
    ]
  },
  {
    "id": "current-camp-deep",
    "category": "Training",
    "title": "Current Training Camp — Daily Plans and Reports",
    "subtitle": "Manage sessions, weather, recovery and rider progress while the camp is running.",
    "overview": "Once the camp is booked, the full camp interface normally opens one in-game day before it begins, provided another camp is not currently active. Use it to manage the actual sessions rather than assuming the booking quote describes every day's outcome.",
    "details": [
      "Check the participants and assigned staff before the camp starts. A booked rider who is medically unavailable may miss training. An assigned staff member can provide support when available; the Staff boost summary shows the active effects.",
      "Read Weather for the camp location and upcoming days. Rain, wind or poor conditions can affect the value of training, fatigue and risk. Consider a lighter day or a day off if conditions deteriorate.",
      "Training program lets you set the whole team or individual riders for the next three camp days. Save training plans after making changes. The next training day's plan must be edited by 23:59 on the previous in-game day; once that deadline passes, the plan is locked.",
      "Day off gives recovery without skill gains. Light training gives a smaller training benefit with an emphasis on recovering fatigue. Normal intensity is the usual camp workload. Hard intensity aims for greater gains but adds fatigue and risk. The actual result depends on the rider and conditions; these choices are not guaranteed outcomes.",
      "Do not set the entire camp to Hard without checking the reports. For example, after two demanding sessions a tired rider may need a day off while a fresher teammate continues with Normal intensity.",
      "Daily camp reports appear after completed days are processed. Use them to see session results, missed riders, fatigue movement and any warnings. Rider progress lets you review daily and total gains for the camp. Recorded camp progress is not necessarily an immediate whole-point increase in permanent skills.",
      "Staff boost summary explains the available support, including development, recovery, organization and risk reduction. Staff improve the conditions of the camp; they do not remove the need to manage fatigue.",
      "After the camp ends, review the completed summary and each rider's condition. Plan recovery and the next race accordingly, especially for riders who completed several demanding days."
    ],
    "tips": [
      "Use in-game time for the plan deadline. If no future days are editable, check whether the camp is ending or the plan is already locked."
    ],
    "relatedLinks": [
      {
        "label": "Open Training Camps",
        "to": "/dashboard/training?tab=camps"
      },
      {
        "label": "Training Camps booking",
        "to": "/dashboard/manual?section=training-camps-deep"
      },
      {
        "label": "Following rider progress",
        "to": "/dashboard/manual?section=rider-development-monitoring"
      },
      {
        "label": "Fitness, fatigue and rest",
        "to": "/dashboard/manual?section=fitness-health-deep"
      }
    ]
  },

  {
    "id": "equipment-category-deep",
    "category": "Equipment",
    "title": "Equipment Categories and Terrain Bonuses",
    "subtitle": "Choose complete, useful equipment rather than the highest price.",
    "overview": "A model's terrain role is its catalog classification. Its actual bonuses are separate values. Compare both when deciding what to buy or assign.",
    "facts": [
      {
        "label": "Equipment categories",
        "value": "Frame, wheelset, tires, groupset, helmet, shoes"
      },
      {
        "label": "Catalog roles",
        "value": "All-round, endurance/cobble, climbing, aero/flat, time trial, general"
      },
      {
        "label": "Bonus types",
        "value": "Flat, hilly, mountain, cobble, time trial, sprint and fatigue reduction"
      }
    ],
    "details": [
      "A frame and wheelset can form the basis of a terrain-focused setup. For example, start by comparing climbing models for mountain races and aero/flat or time-trial models for faster courses. Use the actual bonus numbers rather than relying on the category label alone.",
      "Tires can have terrain-related advantages, including cobble bonuses. Compare their available stock and the route before choosing. A groupset, helmet and shoes can also contribute useful bonuses; do not assume one of these categories is always the most important.",
      "A complete setup uses one selected equipment model from each of the six categories. Choose models from their proper category in the setup editor. The game presents catalog options; do not assume real-world brand or mechanical compatibility rules that are not shown by the game.",
      "A mixed or hilly race may reward a balanced setup more than a narrow specialist setup. Look at the decisive parts of the route, the rider's job and the combined preview. A rider protecting a leader does not necessarily need the same specialized gear as the team's sprinter.",
      "Fatigue-reduction bonuses are worth considering when riders face several demanding stages, but they do not replace recovery or appropriate tactics. No equipment can turn an unsuitable rider into a guaranteed winner.",
      "Compare quality, price, condition and capacity together. An affordable, available Good or Basic item that completes the setup for several riders may be more useful than one Super item that only equips a single rider."
    ],
    "tips": [
      "Use actual catalog bonuses and the setup preview to compare alternatives.",
      "Avoid buying an entire specialist setup before checking how often it will be used."
    ],
    "relatedLinks": [
      {
        "label": "Open Equipment Market",
        "to": "/dashboard/equipment?tab=market"
      },
      {
        "label": "Setup capacity and bonuses",
        "to": "/dashboard/manual?section=equipment-caps-deep"
      },
      {
        "label": "What should I buy first?",
        "to": "/dashboard/manual?section=first-purchases"
      }
    ]
  },
  {
    "id": "equipment-caps-deep",
    "category": "Equipment",
    "title": "Equipment Presets, Capacity and Bonus Limits",
    "subtitle": "A saved setup is not an unlimited inventory of equipment.",
    "overview": "A preset combines equipment models to make race planning easier. Its usable capacity is limited by the least available of its six selected categories. The combined bonus preview is a better guide than adding individual advertised bonuses yourself.",
    "facts": [
      {
        "label": "Capacity",
        "value": "Minimum available quantity among the six selected models"
      },
      {
        "label": "Setup options",
        "value": "Default Race Setup and saved specialist presets"
      },
      {
        "label": "Bonus calculation",
        "value": "Use the combined in-game preview"
      }
    ],
    "details": [
      "Open Equipment > Overview and check Default Race Setup and the preset editor. Choose a model for each category, give a specialist setup an identifiable name, review its bonus preview and save it. Additional preset slots are subject to the access or unlock shown in the interface.",
      "For example, if a complete setup has six available frames, six wheelsets, four sets of tires, six groupsets, six helmets and six pairs of shoes, its displayed capacity is four. Buying two more frames will not solve that shortage; the tires are the limiting category.",
      "A preset does not duplicate physical items. Assigning several riders to the same preset requires sufficient available quantities, and different presets may use the same models. Check warnings on Stage Plans rather than relying on the saved preset name or total owned inventory.",
      "Use the default setup when appropriate, and select specialist presets for relevant stages or riders. Check whether items are currently available rather than merely owned. A maintenance job or other race commitment may reduce the usable quantity.",
      "Equipment bonuses are bounded by the game's calculation. Review the combined preview, especially before paying for another item with a similar bonus. Do not treat percentages or preview values as guaranteed improvements to race position or finishing time.",
      "Compare a well-balanced setup with a specialized alternative using the same upcoming stage and rider role. Change the equipment where it addresses a real need; keep cash for the rest of the race programme."
    ],
    "tips": [
      "Check the limiting category before purchasing more gear.",
      "Review capacity for both squads when race commitments overlap."
    ],
    "relatedLinks": [
      {
        "label": "Open Equipment",
        "to": "/dashboard/equipment"
      },
      {
        "label": "Equipment inventory",
        "to": "/dashboard/manual?section=equipment-inventory-deep"
      },
      {
        "label": "Stage planning",
        "to": "/dashboard/manual?section=stage-plan-deep"
      }
    ]
  },
  {
    "id": "equipment-inventory-deep",
    "category": "Equipment",
    "title": "Equipment Inventory, Condition and Actions",
    "subtitle": "Repair, sell or replace equipment at the right time.",
    "overview": "Inventory records physical equipment, including its current condition and status. An owned item may be unavailable because it is assigned, under maintenance or otherwise restricted.",
    "facts": [
      {
        "label": "Action-eligible statuses",
        "value": "Ready or Worn, subject to the action's rules"
      },
      {
        "label": "Repair threshold",
        "value": "Condition at or below 90% when otherwise eligible"
      },
      {
        "label": "Unavailable for sale/discard",
        "value": "Assigned or In Maintenance"
      }
    ],
    "details": [
      "Open Inventory and filter by equipment category or condition to identify the items that need attention. Ready equipment is normally usable. Assigned equipment is committed elsewhere, In Maintenance equipment is undergoing repair, and Worn equipment needs a condition check.",
      "Used equipment loses condition through racing. Check the gear selected for your next events rather than repairing everything immediately. A low-condition item needed tomorrow is more urgent than an unused spare.",
      "Repair is offered for eligible Ready or Worn items at 90% condition or lower. Open the maintenance quote and check cost and timing. If a repair would leave you short of a necessary component, arrange a substitute before committing.",
      "Compare the repair quote with the price of an appropriate replacement. Repairing a useful specialist item may be sensible; repeatedly repairing a model you no longer use may not be.",
      "Use Sell for eligible unwanted items. The sale quote reflects purchase cost, catalog resale percentage and condition, with a minimum based on purchase cost where a sale is allowed. Check the actual quote; the original purchase price is not the expected resale amount.",
      "Discard permanently removes equipment without sale proceeds. Check that the item is no longer needed and is not assigned or in maintenance. Selling or discarding removes the item from the active inventory.",
      "The First Squad and Developing Team share equipment. Review both teams' needs before selling or repairing a model, and leave usable replacements for important races."
    ],
    "tips": [
      "Do not start maintenance on all copies of an essential component at once.",
      "Use the actual sale and repair quotes; do not estimate proceeds from the original price alone."
    ],
    "relatedLinks": [
      {
        "label": "Open Inventory",
        "to": "/dashboard/equipment?tab=inventory"
      },
      {
        "label": "Setup capacity",
        "to": "/dashboard/manual?section=equipment-caps-deep"
      }
    ]
  },
  {
    "id": "race-supplies-deep",
    "category": "Equipment",
    "title": "Race Supplies, Stock Planning and Fast Purchase",
    "subtitle": "Calculate shortages, replenish only what you need and preserve your Stage Plan.",
    "overview": "The stock check compares the current Stage Plan's requirements with stock available for that stage, including existing reservations. Buying stock and saving a plan are separate actions.",
    "facts": [
      {
        "label": "Bidons / Water Bottles",
        "value": "1–10 per rider in normal road Stage Planning; one-use consumable"
      },
      {
        "label": "Energy Gels",
        "value": "0–4 per rider; at most 2 effective Power Gels"
      },
      {
        "label": "Nutrition Packs",
        "value": "0–2 per rider; one-use consumable"
      },
      {
        "label": "Race Jersey Complete",
        "value": "10 stage uses per unit; recommended"
      },
      {
        "label": "Rain Jackets",
        "value": "25 stage uses per unit; optional weather item"
      },
      {
        "label": "Default road-stage quantities",
        "value": "2 bidons, 2 gels, 1 nutrition pack per rider"
      }
    ],
    "details": [
      "Start with the selected riders and route. The road Stage Planning controls use the same per-rider quantities for the whole team. The defaults are two bidons, two gels and one nutrition pack per rider. Choose between one and ten bidons, zero and four gels, and zero and two nutrition packs. These are selection limits, not recommended amounts for every race.",
      "Read Stage Supply Effects as a team-average planning preview, not a speed bonus or a promise of the exact race outcome. Each usable bidon per rider adds 0.6% energy saving and 0.6% fatigue reduction. Each usable gel adds 1.5% energy saving and 0.75 Race Support points. Each usable nutrition pack adds 3% energy saving and 1.5 post-stage recovery points. A usable jersey per rider adds 1.5 support points and 0.75% fatigue reduction.",
      "Power Gels are a separate late-race live-energy effect: the preview counts at most two effective gels per rider, at five live-energy points each (maximum ten). Gels three and four can still improve the general supply preview; they do not increase that separate live-energy maximum. Available stock can reduce the effective gel count.",
      "For example, with six riders, three bidons, two gels, one nutrition pack and a usable jersey for each rider, full stock gives a preview of 7.8% energy saving, 2.55% fatigue reduction, 3 support points, 1.5 recovery points and up to 10 live-energy points from Power Gels. These values affect different systems; do not sum them into a single performance percentage.",
      "A shortage reduces the positive effect to the amount actually usable in the preview. If any planned bidons, gels or nutrition packs are short, the preview adds one 3% fatigue penalty, not 3% for every missing item or category. Deliberately selecting zero gels or nutrition is not itself a stock shortage.",
      "Calculate consumables across stages. For example, six riders using three bidons, two gels and one nutrition pack each need 18 bidons, 12 gels and six packs per stage. Across three identical stages that is 54 bidons, 36 gels and 18 packs, assuming the same riders and allocations. Check actual stage-specific availability before each race.",
      "Jerseys and jackets are reusable. Six riders using one jersey on three stages use 18 rider-stage uses, not necessarily 18 new jerseys. You still need enough usable units for the riders competing simultaneously. Check remaining uses and weather requirements; depleted durable supplies cannot provide protection.",
      "A jersey shortage does not exclude riders. The displayed rules specify a proportional penalty up to 30% less positive preparation bonuses, 8% more in-stage energy use and 15% more post-stage fatigue at full shortage. Rain jackets do not block participation either; they protect against exposure in rain or cold. The stage planner automatically selects jackets for all riders in qualifying weather (temperature below 15°C, rain probability at least 40%, precipitation at least 2 mm, or a matching rain, storm, shower, snow or cold weather description). Wind alone is not the jacket trigger. Check the actual stage weather and jacket stock.",
      "When editing an eligible Stage Plan, scroll to Stage stock check. Fast Purchase displays the shortage and buys only the missing amounts across the five supply types. It uses standard club purchase permissions, prices and applicable sponsor discounts, not account Coins.",
      "If a plan requires 48 bidons and 12 are available, the button can buy 36. It checks live availability again before ordering so a recent purchase can reduce the actual order. If nothing is missing, there is nothing to buy. The feature is unavailable for time-trial stages where supplies are disabled, locked or read-only plans, or when live stock cannot be refreshed.",
      "The purchase refreshes stock availability and Stage Supply Effects while preserving the unsaved draft, selected riders, assignments and tactics. It does not navigate away, submit or save the plan. Save the Stage Plan separately before its deadline.",
      "If you lack cash or a purchase fails partway through multiple items, previously completed orders remain valid. Review the refreshed shortages and any purchase message before trying again; do not assume the whole purchase was reversed. Avoid repeating a purchase while its result is uncertain.",
      "Use Equipment > Race Supplies to buy a planned reserve for several future stages. Where Premium auto-restock controls are available, review the threshold and order quantity before saving; the displayed manual restock action uses those rules. Do not confuse those rules with Fast Purchase for one stage, or assume they guarantee future stock.",
      "Both squads draw from the main club's stock. Check the reservation-aware Stage stock check for the specific race and stage; the general inventory quantity can be higher than the amount available for that particular plan.",
      "Earlier saved stage commitments can reduce the consumables available to later stages. Reusable kits and jackets also have date-specific availability: a unit cannot be assumed available to both squads racing on the same day. A saved reservation is not the same as actual consumption, and a purchase is not a reservation. The live Stage stock check is the authoritative quantity to use when planning; recheck it after changing plans or when another stage finishes.",
      "Road-stage supply controls and Fast Purchase are disabled for time-trial stages in the current planning interface. Do not buy road-stage quantities solely because a time trial is next; use the event-specific planning screen."
    ],
    "tips": [
      "Check stock again after each stage and before plan deadlines.",
      "Use the example calculations as planning aids, not mandatory allocations."
    ],
    "relatedLinks": [
      {
        "label": "Open Race Supplies",
        "to": "/dashboard/equipment?tab=race-supplies"
      },
      {
        "label": "Open Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Stage Plan guide",
        "to": "/dashboard/manual?section=stage-plan-deep"
      },
      {
        "label": "Beginner purchasing priorities",
        "to": "/dashboard/manual?section=first-purchases"
      }
    ]
  },
  {
    "id": "technical-sponsor-deep",
    "category": "Equipment",
    "title": "Technical Sponsor Equipment Support",
    "subtitle": "Separate immediate cash from a limited discount fund.",
    "overview": "Technical sponsorship supports equipment purchases in addition to immediate cash. The equipment fund is restricted to eligible sponsor-branded discounts; it is not another balance that can pay salaries or transfer fees.",
    "facts": [
      {
        "label": "Cash paid now",
        "value": "Immediate gross cash component"
      },
      {
        "label": "Equipment support",
        "value": "Restricted discount budget; no fixed unit cap"
      },
      {
        "label": "Unused fund",
        "value": "Expires at season end"
      }
    ],
    "details": [
      "Before signing a technical sponsor, open the offer's calculated package. Compare total contract value, cash paid now, equipment fund and the percentage discounts for eligible categories. A higher total does not necessarily mean more cash at signing.",
      "Only the cash support component is credited as cash at signing. The equipment support budget is tracked separately and is used through eligible sponsor-branded equipment purchase discounts. You cannot withdraw it to pay wages, race entry costs or unrelated purchases.",
      "Check Equipment Overview for the active sponsor and available support. The discount depends on the eligible brand and category and the remaining support budget. There is no fixed number of discounted units; the fund and purchase eligibility are the limits.",
      "For example, an illustrative 30,000 package consisting of 10,000 cash and 20,000 equipment support gives 10,000 gross immediate cash, not 30,000. If an eligible item priced at 1,000 receives a 20% discount and the fund can cover it, the purchase quote would show 200 support and 800 to pay. Always use the actual quote, especially near fund exhaustion.",
      "Compare the market's effective unit price and quantity-specific quote with alternatives. A discounted but unsuitable or unnecessary model still consumes club cash and support. Buy gear that addresses a genuine setup, condition or stock shortage.",
      "Fast Purchase uses the same authorized supply purchase mechanism and any applicable discounts, not a separate price rule. Do not assume every race supply qualifies for technical sponsor support; check the actual purchase outcome.",
      "Unused equipment support expires at season end. Plan eligible purchases you genuinely need before the fund expires, but do not spend cash unnecessarily just to use the fund. Maintenance, physical stock limits and condition loss still apply."
    ],
    "tips": [
      "A cash-heavy package may be better for a club already well equipped; a suitable equipment fund can help a club planning upgrades.",
      "Compare actual purchase quotes, not discounts alone."
    ],
    "relatedLinks": [
      {
        "label": "Open Equipment",
        "to": "/dashboard/equipment"
      },
      {
        "label": "Open Sponsors",
        "to": "/dashboard/finance?tab=sponsors"
      },
      {
        "label": "Sponsor types and payments",
        "to": "/dashboard/manual?section=sponsors-deep"
      },
      {
        "label": "Equipment presets and capacity",
        "to": "/dashboard/manual?section=equipment-caps-deep"
      },
      {
        "label": "Beginner purchasing priorities",
        "to": "/dashboard/manual?section=first-purchases"
      }
    ]
  },
  {
    "id": "facilities-overview-deep",
    "category": "Infrastructure",
    "title": "Facilities — Levels, Unlocks and Specialist Benefits",
    "subtitle": "Understand all ten buildings, their prerequisites and the effects shown in the facility guide.",
    "overview": "Facilities have different maximum levels and benefits. Open a building's detailed level guide to see its current and future effects. The following figures describe the configured facility rules and displayed guide, not guaranteed improvements to race results.",
    "facts": [
      {
        "label": "Maximum level 5",
        "value": "Club House, Training Center, Medical Center"
      },
      {
        "label": "Maximum level 4",
        "value": "Mechanics Workshop, Scouting Office"
      },
      {
        "label": "Maximum level 2",
        "value": "Youth Academy"
      },
      {
        "label": "Maximum level 1",
        "value": "Residential Campus, Sprint Circuit, Climbing Center, Team Time Trial Center"
      }
    ],
    "details": [
      "Club House: the detailed guide lists staff payroll reductions from 2% at level 1 to 10% at level 5. From level 2 it also lists rider payroll reductions (1–4%) and monthly tax rebates (2–10%); eligible operating-cost rebates range from 1–7% across levels 1–5. Level 2 unlocks the Sport Director slot. Read the actual finance entries for eligible costs; a rebate is not a reduction of every bill.",
      "Training Center: the level guide lists regular development bonuses of 3%, 6%, 9%, 12% and 15% across levels 1–5 for First Team and U23. Coaching effectiveness, training risk and fatigue-load support improve at higher levels. Level 3 opens a second Trainer slot and level 5 a third according to the detailed guide. Do not confuse development percentages with immediate skill points or race speed.",
      "Medical Center: the guide shows preventable injury/illness risk reductions of 3–15%, recovery-duration reductions of 4–20% and rehabilitation fatigue-floor reductions of 1–5 points across levels 1–5. Level 1 adds a second Physio slot, level 2 a Nutritionist slot, level 3 a second Doctor and third Physio, and levels 4–5 additional Physio slots. These benefits do not guarantee that riders avoid injury.",
      "Mechanics Workshop: the detailed guide lists Mechanic capacities of 2, 3, 4 and 5 at levels 1–4, repair-speed benefits of 5%, 12%, 22% and 35%, and repair-cost reductions of 0%, 8%, 16% and 25%. Equipment condition-loss and mechanical-risk benefits also improve. Use actual repair quotes and capacity shown in the game; some older upgrade descriptions list different percentages.",
      "Scouting Office: levels 1–4 display Basic, Solid, Strong and Elite report-quality caps, with scout capacity rising from two to five. The detailed guide describes approximate 10-, 5- and 3-point attribute ranges at the first three levels and possible exact values with Elite-quality scouts at level 4. A facility cap is not a guarantee of every scout's report quality.",
      "Youth Academy facility: level 1 provides U23 regular development +6% and race development +5%, and U16 regular development +8% and race development +6%. Level 2 provides U23 +12% regular and +10% race development, U23 Head Coach development effectiveness +10% and off-focus decay reduction 20%; U16 +15% regular and +12% race development, with a separate +12% Head Coach effectiveness benefit. Level 1 unlocks the U23 Head Coach slot, subject to the role's other requirements. Initial U16 academy activation is separate and does not require this building.",
      "Sprint Performance Circuit requires Training Center level 2. Its configured build costs 700,000, takes 120 in-game days and has 4,000 monthly maintenance. It boosts Sprint-focused development by 4% First Team, 8% U23 and 12% U16, plus 5% relevant U23/U16 race development.",
      "Climbing Performance Center requires Training Center level 2. Its configured build costs 800,000, takes 150 in-game days and has 5,000 monthly maintenance. It provides the same 4% / 8% / 12% development bonuses for Climbing focus and 5% relevant U23/U16 race development.",
      "Team Time Trial Center requires Training Center level 2. Its configured build costs 1,200,000, takes 180 in-game days and has 7,000 monthly maintenance. Time Trial development bonuses are 4% First Team, 7% U23 and 10% U16, with 5% U23/U16 TTT race development and a configured 5% TTT pacing-efficiency effect. This is not a guaranteed 5% reduction in finishing time.",
      "Team Residential Campus requires Youth Academy facility level 1. Its configured build costs 850,000, takes 180 in-game days and has 6,000 monthly maintenance. It waives eligible home-base accommodation costs for riders and permanent staff, and provides 5% U23/U16 recovery effectiveness support. Away-race and training-camp hotels still cost money.",
      "These four specialist facilities together cost 3,550,000 to construct and 22,000 per in-game month to maintain, excluding prerequisites and other club costs. Verify the current quote before ordering. For a beginner, completing one useful basic facility is generally more practical than committing to every specialist project."
    ],
    "tips": [
      "Compare facility benefits with your actual staff, race programme and development squads.",
      "Use the current level guide and finance records where older summary text differs; check the live quote before starting an upgrade."
    ],
    "relatedLinks": [
      {
        "label": "Open Infrastructure",
        "to": "/dashboard/infrastructure"
      },
      {
        "label": "Construction and upkeep",
        "to": "/dashboard/manual?section=facility-jobs-deep"
      },
      {
        "label": "Rider development",
        "to": "/dashboard/manual?section=rider-development-potential"
      },
      {
        "label": "Scouting reports",
        "to": "/dashboard/manual?section=scouting-deep"
      },
      {
        "label": "Finance planning",
        "to": "/dashboard/manual?section=finance-health-deep"
      }
    ]
  },
  {
    "id": "facility-jobs-deep",
    "category": "Infrastructure",
    "title": "Construction Jobs, Maintenance and Cancellation",
    "subtitle": "Understand upfront payments, game-time completion and available project capacity.",
    "overview": "A facility upgrade is a construction job, not an instant purchase. It progresses to a target level and has a cost, a completion date and a limited project slot. Built facilities may also incur recurring maintenance.",
    "facts": [
      {
        "label": "Facility construction",
        "value": "Up to 2 active facility upgrade jobs"
      },
      {
        "label": "Timing",
        "value": "Construction duration and completion in game days"
      },
      {
        "label": "Cost",
        "value": "Upfront construction payment plus applicable monthly maintenance"
      }
    ],
    "details": [
      "Open a facility's details and compare the current level with the next level. Check the prerequisite, price, duration, benefit and monthly maintenance. A facility cannot be upgraded beyond its configured maximum or have a second pending upgrade for the same building.",
      "Check the construction slots indicator: up to two facility upgrade jobs can be pending at once. Vehicle deliveries use separate garage capacity.",
      "Start Build or Upgrade only when the club can afford it. The construction cost is charged through Finance when the job starts. The completion date is measured in game time; use the in-game clock rather than real-world days.",
      "While a job is pending, check its target level and completion date in the job list. Do not plan on the next level's staff unlocks or bonuses before the building is completed. Check the new level and applicable staff capacity afterwards.",
      "Facility upkeep continues beyond the original build cost. The specialist facility maintenance process charges completed buildings at the start of the in-game month. For example, a completed Sprint Performance Circuit adds 4,000 monthly upkeep under the configured values. Allow for all built facilities in your reserve.",
      "If you need to cancel a pending facility job, review its cancellation quote. The interface describes a full refund when cancelled immediately and a potentially smaller refund later. Confirm only if the actual refund and loss of progress are acceptable.",
      "Vehicle delivery cancellation is separate: the interface describes a full refund for cancelled pending deliveries. Confirm that cancellation succeeds and check the returned cash in Transactions; do not assume the same refund rule applies to a facility.",
      "If the expected completion or refund does not appear, record the game date, job and transaction and use support. Do not start a duplicate project to compensate."
    ],
    "tips": [
      "Schedule upgrades before you need the unlocked capacity, not on the race deadline.",
      "Check cash after construction and after the next monthly maintenance charge."
    ],
    "relatedLinks": [
      {
        "label": "Open Infrastructure",
        "to": "/dashboard/infrastructure"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Facility benefits",
        "to": "/dashboard/manual?section=facilities-overview-deep"
      },
      {
        "label": "Vehicle delivery",
        "to": "/dashboard/manual?section=assets-deep"
      },
      {
        "label": "Emergency debt",
        "to": "/dashboard/manual?section=liquidation-deep"
      }
    ]
  },
  {
    "id": "assets-deep",
    "category": "Infrastructure",
    "title": "Race Assets — Garage, Delivery, Assignment and Repair",
    "subtitle": "Choose support vehicles by their job, condition, availability and cost.",
    "overview": "Race assets provide different types of support when selected for the event. The garage manages owned vehicles and pending deliveries; the Race Plan determines which available assets support a particular race.",
    "facts": [
      {
        "label": "Asset types",
        "value": "Team Cars, Team Bus, Equipment Van, Mobile Workshop, Medical Van"
      },
      {
        "label": "Garage capacity",
        "value": "Owned assets and pending deliveries occupy slots"
      },
      {
        "label": "Repair eligibility",
        "value": "Condition below 100%, not assigned, in repair or assignment-locked; final quote applies"
      }
    ],
    "details": [
      "Team Cars provide race support such as feeding coverage, tactical communication, mechanical/incident response and fatigue support. Check the selected race's team-car requirements and available fleet. More cars are not automatically useful if they are not needed or selected.",
      "Team Buses support travel comfort, fatigue control and recovery, especially over a sequence of stages. Equipment Vans support bicycle and spare-part logistics. Mobile Workshops support technical response and mechanical reliability, and Medical Vans support health response and injury protection.",
      "Open the asset type in Infrastructure > Assets and compare its available tiers, price, condition and support values. The garage shows owned assets, pending delivery, open slots and locked slots. Some additional slots are available during Premium or can be permanently unlocked with Coins as displayed; buying a slot does not purchase a vehicle.",
      "Choose an available slot and order an appropriate asset for delivery. Read the delivery duration and expected game date. Pending deliveries already consume garage capacity and cannot be assigned to races before arrival.",
      "After delivery, select suitable available assets in Race Preparation. A vehicle committed to one event or locked by an assignment may be unavailable to another squad or event. Read the actual availability rather than counting all vehicles in the garage as free.",
      "Assets used in racing can lose condition. Inspect condition before an important race block; open Repair to review cost and duration. The repair action requires condition below 100% and excludes assigned, already-in-repair and assignment-locked assets in the current UI. The server quote decides final eligibility.",
      "If you no longer need an asset, use Sell where permitted and review the actual sale quote. Assignment or lock can prevent sale. Do not sell a needed car merely to clear a slot or assume the original price will be returned.",
      "If a pending delivery is unnecessary, use its cancellation action and check the refund in Finance. If the garage is full, compare cancellation, selling an eligible spare or unlocking additional capacity rather than blindly placing a new order.",
      "Read vehicle effects by channel: support, fatigue, recovery, health or mechanical reliability. These are not a single speed percentage. Select the assets that address the race's needs and compare the resulting Race Preparation preview.",
      "A beginner should first ensure enough suitable available cars and essential race support for accepted events. A larger specialist fleet can wait until the club's programme and finances justify it. Budget for repairs and delivery lead times as well as purchase prices."
    ],
    "tips": [
      "Keep an available replacement before sending an essential vehicle for repair.",
      "Check concurrent First Team and Developing Team race commitments before purchasing or selling vehicles."
    ],
    "relatedLinks": [
      {
        "label": "Open Infrastructure",
        "to": "/dashboard/infrastructure"
      },
      {
        "label": "Open Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Race preparation effects",
        "to": "/dashboard/manual?section=race-preparation-bonuses-deep"
      },
      {
        "label": "Construction and delivery",
        "to": "/dashboard/manual?section=facility-jobs-deep"
      },
      {
        "label": "Budget planning",
        "to": "/dashboard/manual?section=finance-health-deep"
      }
    ]
  },
  {
    "id": "season-calendar-deep",
    "category": "Calendar and Races",
    "title": "Season Calendar and Scheduling",
    "subtitle": "Build a realistic programme around riders, staff and deadlines.",
    "overview": "A good calendar gives riders time to recover and gives the manager time to prepare. Look ahead rather than reacting to the next race only.",
    "details": [
      "Use the Season view to see races, training camps, events and holidays. Move between dates and months to inspect upcoming commitments.",
      "Check the game clock before acting on a deadline. An in-game day may progress while you are offline; do not rely on the real-world calendar.",
      "Consider the entire duration of a stage race, not just its start date. Leave enough time for travel, recovery and subsequent commitments where applicable.",
      "Avoid assigning the same rider or essential employee to overlapping races or camps. Check actual availability when creating each Race Plan; a calendar entry alone does not reserve every resource.",
      "Plan around your strongest riders. For example, give a tired climber time to recover before a mountain stage race rather than entering every event that opens.",
      "Premium season planning tools can show accepted events, planning states and saved stage-plan progress. They help identify missing preparation but do not replace the required submissions.",
      "Check finances before adding another race. Compare likely travel, staff, equipment and supplies costs against your available cash; prize money is not guaranteed."
    ],
    "relatedLinks": [
      {
        "label": "Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      }
    ]
  },
  {
    "id": "race-calendar-deep",
    "category": "Calendar and Races",
    "title": "Race Applications and Team Selection",
    "subtitle": "Understand eligibility, acceptance estimates and entry status.",
    "overview": "An open application window is an opportunity to request entry, not a guarantee of acceptance. Read the actual race rules and review the outcome before committing resources.",
    "details": [
      "Use Races to compare categories, countries, dates, race types, team limits and application statuses. Some events are watch-only for ordinary clubs.",
      "Not open means the application window has not started. Open means applications may be possible subject to eligibility. Closed means normal new applications are no longer available. Active, finished and cancelled races do not accept ordinary new entries.",
      "Open Race Detail and review eligibility, minimum and maximum riders per team, target and maximum teams and the applicable deadlines. Competition or division restrictions may prevent entry even when the window is open.",
      "The application preview can display an estimated acceptance chance and competition pressure. Treat this as an estimate, not a confirmed place or a promise that applying earlier improves selection odds.",
      "Confirm the application and check the resulting club entry status. A pending application still needs a selection decision; do not confuse it with acceptance.",
      "Check the final team-list announcement and your notifications for the outcome. Rejection means you should look for another suitable event rather than assume that a team place is reserved.",
      "If you change your plans, use the cancellation option only when available. Wait for confirmation and check the updated status. Review any displayed financial consequences before confirming; do not assume withdrawal is always free or that re-entry is guaranteed.",
      "Once accepted, open Race Preparation and complete the required plan before the event-specific submission deadline. Do not wait until race morning."
    ],
    "relatedLinks": [
      {
        "label": "Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      }
    ]
  },
  {
    "id": "race-detail-deep",
    "category": "Calendar and Races",
    "title": "Race Detail — Rules, Participants and Route",
    "subtitle": "Read the event information before applying or preparing.",
    "overview": "Race Detail is the reference for an individual event. Its dates and entry limits are more useful than a generic assumption about how many days before a race registration closes.",
    "details": [
      "Read the application window, team-list announcement and rider submission deadline as separate dates. Some events, particularly around the start of a season, can have different timing. Follow the actual event dates rather than applying a universal countdown.",
      "Check the target and maximum team counts, rider limits, category and prize fund where displayed. The team participant list and the eventual rider start list are not the same thing.",
      "Inspect every stage before choosing a squad. Distance, terrain, elevation, finish type, sprint and mountain points indicate which riders may be useful.",
      "Weather and route information help with preparation; check updated conditions close to the race where available.",
      "During or after the event, use the available live, replay, commentary and results views. Stage races can have General, Points, Mountain, Young and Team classifications depending on their rules.",
      "Use the official results and classifications to review performance; an Overview notification is a summary rather than a replacement for the race record."
    ],
    "relatedLinks": [
      {
        "label": "Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      }
    ]
  },
  {
    "id": "stage-terrain-points",
    "category": "Calendar and Races",
    "title": "Terrain, Team Tactics and Points Objectives",
    "subtitle": "Match your overall team strategy to the profile and classification you want to target.",
    "overview": "Team tactics set the general approach. Individual phase commands refine it, but a plan still depends on rider ability, energy and race circumstances.",
    "details": [
      "Balanced: a sensible default when the outcome is uncertain or the squad lacks a clear specialist. It avoids committing the entire team to expensive early work.",
      "Aggressive: encourages a higher rhythm and more active racing. Use when you need to create opportunities or disrupt a stronger team; avoid as a default for tired squads or long stage races because extra effort costs stamina.",
      "Sprint Control: use on a plausible bunch-sprint stage with a capable sprinter and helpers. Control threatening moves and preserve the sprinter. Avoid spending the whole team chasing when a teammate is already in a useful breakaway.",
      "Breakaway Support: use when a stage win from a move is more realistic than a bunch finish or when you want a suitable rider ahead. Avoid sacrificing a realistic GC or sprint objective without a reason.",
      "GC Protection: use when defending or supporting a general-classification contender. Keep the leader sheltered and use helpers for work; this may sacrifice individual opportunities.",
      "Climber Support: use on mountain or demanding uphill stages when you have a strong climber or GC contender. Avoid setting a hard mountain objective for riders who lack climbing ability or freshness.",
      "Flat stages favor sprint and pace specialists; hilly stages can reward acceleration and climbing; mountain stages reward climbing and endurance. Cobbles and time trials require suitable rider skills and equipment.",
      "Check where intermediate sprints and KOM gates occur. A rider ahead of the peloton may reach a gate first; a point contest in the peloton does not automatically award the highest available points.",
      "Fight for Sprint Points and Fight for KOM Points are available planning instructions. Their current mapping follows the rider's stage role rather than forcing a separate points sprint. Give the rider a suitable role and position for the intermediate gate. Do not assume the instruction guarantees an attack or an award of points."
    ]
  },
  {
    "id": "replay-results-deep",
    "category": "Calendar and Races",
    "title": "Race Results, Classifications and Replays",
    "subtitle": "Read the official result and learn from what happened.",
    "overview": "Race Detail presents stage results, available classification snapshots and replay information. A replay explains the stored official calculation; it is not a second race.",
    "details": [
      "Open Race Detail, choose the correct stage and inspect its Results. A stage result describes that day's finish, while cumulative classifications describe the race up to the selected stage where standings are available.",
      "Read elapsed times and gaps relative to the relevant leader. Riders may share an official group time; finishing position and time gap are not identical measures. Use the published result rather than estimating time from replay animation.",
      "General Classification (GC) ranks eligible riders by cumulative official time, including applicable adjustments such as time bonuses when the race uses them. A stage winner is not necessarily the GC leader.",
      "Points classification accumulates the applicable sprint and finish points under the event's scoring rules. A rider can collect useful points without winning a stage.",
      "Mountain classification accumulates KOM points at designated climbs under the race's rules. Check actual point results and crossing order; riders already ahead can take points before the peloton arrives. See Terrain, Team Tactics and Points Objectives for the limitations of points instructions.",
      "Young classification compares eligible young riders according to the event's rules. Team classification compares eligible teams using the event's team scoring rules. Do not assume every race offers all five classifications.",
      "Distinguish finished riders from DNS, DNF and other recorded non-finishing statuses. Check the full standings and any recorded reason before judging a missing rider's result.",
      "Replay availability depends on stage state and access. Your own team's race replay is intended to be available whether you are a Free or Premium manager. Premium or a Coin unlock can provide access to other world races. If an available replay of your own team's race asks you to pay, report the race and stage before purchasing an unlock.",
      "Use the replay timeline, group positions, time gaps and commentary to see where an attack, chase, climb, mechanical incident or other event changed the race. Replay checkpoints summarize the official calculation, not every moment of a rider's movement.",
      "If a replay is unavailable or appears inconsistent with the official result, note the race, stage and displayed message. A weather-cancelled stage may have no replay or result. Do not purchase access again just to troubleshoot a missing replay.",
      "After a multi-day stage, review the cumulative standings and squad condition before editing the next unlocked Stage Plan. Protect a valuable GC position, adjust point objectives or give tired helpers a less demanding job as appropriate."
    ],
    "relatedLinks": [
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Calendar",
        "to": "/dashboard/calendar"
      }
    ]
  },
  {
    "id": "race-engine-basics",
    "category": "Calendar and Races",
    "title": "How the Race Engine Decides Results",
    "subtitle": "Understand performance, race groups, energy and incidents.",
    "overview": "A result reflects the interaction of rider ability, condition, preparation, tactics and the events of the race. No single rating or command guarantees victory.",
    "details": [
      "Route suitability matters more than a single Overall rating. Compare sprint, climbing, time-trial and endurance skills with the actual route and finish, not just the headline race category.",
      "Fatigue represents accumulated workload before and after a race; remaining energy or stamina represents the rider's ability to sustain effort during the stage. They are related but are not interchangeable. Health, morale and sharpness also influence readiness.",
      "Riding in a sheltered group can save energy compared with doing exposed work. Attacking, chasing and setting a hard pace can consume resources needed later. A strong rider who spends too much early may be unable to respond at the finish.",
      "The peloton is the main group. A breakaway is a smaller group ahead; chase groups may form between the two, and dropped groups can lose contact behind. A breakaway's survival depends on the riders, terrain, gap, cooperation and pursuit, rather than a guaranteed success from selecting Attack.",
      "Climbs and hard efforts can split groups. A rider who loses contact may have to work to return; conserving energy before decisive terrain can help avoid this situation.",
      "Equipment, supplies, staff and support vehicles can help performance, efficiency, recovery or reliability through different channels. They cannot compensate for every tactical or fitness disadvantage.",
      "Crashes and mechanical incidents can cost time, disrupt a group or prevent a rider from finishing. Medical and technical support can reduce certain risks or consequences, but cannot eliminate incidents.",
      "DNS means Did Not Start; DNF means Did Not Finish. Neither is a normal finishing position. Check the recorded reason when available rather than assuming every missing rider crashed.",
      "After a stage, persistent fatigue and health consequences can carry into the squad and affect subsequent stages. Check current condition before the next preparation decision; do not assume every overnight recovery is complete.",
      "The current manual describes pre-race Stage Plans and stored official race calculations. It does not promise that changing commands while watching a replay alters the official result."
    ],
    "relatedLinks": [
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Calendar",
        "to": "/dashboard/calendar"
      }
    ]
  },
  {
    "id": "race-preparation-bonuses-deep",
    "category": "Race Preparation",
    "title": "Race Preparation Bonuses: What Connects to the Race",
    "subtitle": "Where support points come from, what they affect and how to read the combined benefit.",
    "overview": "Race Preparation does not create one single percentage bonus. Different choices feed different race-engine channels: direct rider performance, energy use, fatigue, recovery, injury protection, mechanical reliability, tactical support and resource wear. The same preparation can therefore help in several different ways without guaranteeing victory.",
    "facts": [
      {
        "label": "Five support groups",
        "value": "Race Support, Fatigue Control, Recovery Support, Health Protection, Mechanical Reliability"
      },
      {
        "label": "Support-group cap",
        "value": "30 points in each group"
      },
      {
        "label": "Separate channels",
        "value": "Equipment performance and race-supply effects are applied separately from the five support groups"
      },
      {
        "label": "Passive staff with race effects",
        "value": "Team Doctor and Mechanic"
      },
      {
        "label": "No passive race-speed bonus",
        "value": "Sport Director, Head Coach and Scout Analyst have no separate flat race-speed bonus"
      }
    ],
    "details": [
      "The Race Preparation preview first collects exact effects from selected support sources. Each mapped effect is placed into one of five support groups. For example, a +2% medical-response effect contributes 2 Health Protection points, while a +1% post-stage recovery effect contributes 1 Recovery Support point.",
      "Race Support mainly represents feeding, team-car coverage, logistics, communication and incident support. It can reduce in-stage energy cost, improve non-neutral tactical capability and slightly strengthen health/mechanical protection.",
      "Fatigue Control reduces race and travel fatigue pressure. Together with Recovery Support it lowers post-stage fatigue and improves recovery after the stage.",
      "Recovery Support improves post-stage recovery. It is especially valuable during stage races where the next stage follows quickly.",
      "Health Protection lowers the chance that a health incident becomes a meaningful injury or illness problem.",
      "Mechanical Reliability lowers mechanical-problem probability and reduces time lost when a mechanical incident does happen.",
      "Support vehicles feed these groups automatically when selected. Team cars can add race support, feeding, communication, mechanical response and incident response. Team buses can add fatigue and recovery support. Medical vans can add health protection and recovery. Equipment vans and mobile workshops can add mechanical reliability and equipment protection.",
      "Team policies can also contribute. Better travel can improve morale-related support, better accommodation can improve recovery, and better logistics can add Race Support. Baseline policies may provide no extra points.",
      "Team Doctor passive bonuses are automatic when the doctor is selected for Race Preparation. Existing doctor skills can lower injury/illness risk, shorten recovery duration, add daily recovery and lower the fatigue floor. These are real medical effects, not advice or automation.",
      "Mechanic passive bonuses are automatic when the mechanic is selected. Existing mechanic skills can improve setup quality, reduce mechanical risk and reduce equipment condition loss. Maintenance-speed and maintenance-cost bonuses continue to matter outside the race as well.",
      "Sport Director staff can provide tactical suggestions, advisory support and automation features, but there is currently no separate passive flat race-performance bonus just for having a Sport Director assigned. Head Coach bonuses belong primarily to training/development, and Scout Analyst bonuses belong to scouting.",
      "Equipment is a separate rider-level performance channel. The engine calculates a stage-specific equipment percentage from the selected setup, terrain fit and equipment condition. A +5% equipment effect means a rider with a stage-specific skill score of 76 gains about 3.8 suitability points from equipment before other readiness adjustments.",
      "Race supplies are a separate channel. The Stage Supply Effects preview calculates team-average benefits from planned quantities limited by available stock. Ordinary gel effects can use up to four gels per rider; the separate Power Gel live-energy preview uses at most two effective gels. Do not add live-energy points to energy-saving percentages. See the detailed supply guide for the coefficients, weather triggers and shortage examples.",
      "Do not add every displayed percentage together and call it total performance. A 10% energy saving, 6% fatigue reduction and 15% lower mechanical time loss affect different systems and are not a 31% speed bonus.",
      "Example: a preparation with Race Support 9, Fatigue Control 2, Recovery Support 2, Health Protection 4 and Mechanical Reliability 7 gives about 1.95% lower in-stage energy cost, 3% lower post-stage fatigue, +0.6 recovery points, 6.6% lower health-incident risk, 19.3% lower mechanical-incident risk and 15.35% lower mechanical time loss before separate equipment, supply and weather effects are added.",
      "A well-prepared team therefore gains better efficiency and reliability, but rider skills, terrain fit, fatigue, sharpness, tactics, race dynamics and incidents still decide the final result."
    ],
    "tips": [
      "Read each bonus by its channel instead of looking for one total percentage.",
      "Match equipment to the stage profile, carry enough supplies and select support assets/staff that solve the risks of the event.",
      "For stage races, recovery and fatigue control can be as valuable as direct stage-performance bonuses."
    ],
    "relatedLinks": [
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Equipment",
        "to": "/dashboard/equipment"
      },
      {
        "label": "Staff",
        "to": "/dashboard/staff"
      },
      {
        "label": "Race supply effects and stock planning",
        "to": "/dashboard/manual?section=race-supplies-deep"
      }
    ]
  },
  {
    "id": "race-plan-deep",
    "category": "Race Preparation",
    "title": "Race Plan — Riders, Staff, Vehicles and Costs",
    "subtitle": "Build a balanced startlist and choose support that fits the event.",
    "overview": "Choose resources according to the race profile, squad availability and budget. A more expensive package does not automatically produce a better result.",
    "details": [
      "Choose the participating squad first. Changing between the first squad and Developing Team resets selected riders and the tactical planner; support resources remain shared by the club.",
      "Select at least the minimum and no more than the maximum number of riders shown for the race. Check fatigue, medical availability, terrain skills and existing commitments. A high Overall alone is not enough.",
      "For a flat race, consider a sprinter and useful lead-out or support riders. For a mountain stage race, prioritize climbing, endurance and teammates who can support a protected leader. Do not select an unfit rider simply because their skills are high.",
      "Select available race staff. A Sport Director can assist with tactical suggestions and contribute race support; doctors, physios and nutritionists address health and recovery, while mechanics support technical reliability. Check the actual bonus preview.",
      "Choose assets from the available team bus, equipment van, mobile workshop, medical van and team-car slots. Check condition and overlapping assignments; the same vehicle cannot fill multiple slots.",
      "Select an equipment setup that fits the event, and review inventory capacity. A setup may be limited by its least available component, so not every rider can necessarily use it.",
      "Check water bottles, energy gels, nutrition packs, race jersey kits and rain jackets against stock and expected stage needs. Reserve supplies for the event and configure their use in Stage Plans.",
      "Refresh Quote after changing the package. Review validation errors, warnings, costs and bonus breakdowns. Budget for normal race expenses rather than relying on possible prize money.",
      "Save the draft if you are still deciding. When ready, submit and verify confirmation; resources may become unavailable for overlapping events after submission.",
      "For eligible U23 entries, choose between manual Sport Director planning and automatic U23 Head Coach planning. Select the required coach before confirming automation."
    ],
    "relatedLinks": [
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      }
    ]
  },
  {
    "id": "stage-plan-deep",
    "category": "Race Preparation",
    "title": "Stage Plans — Preparing Each Stage",
    "subtitle": "Set roles, tactics, equipment and supplies before the stage locks.",
    "overview": "A submitted Race Plan establishes the startlist. A Stage Plan tells those riders how to approach a particular stage.",
    "details": [
      "Select a stage and inspect its route, distance, terrain, finish, sprint and mountain points, and weather where available.",
      "Choose an objective suited to the riders and stage: for example, protect a GC contender, support a sprinter, or give a suitable rider freedom to pursue a breakaway. Assign compatible roles and individual instructions.",
      "Choose stage equipment with the terrain, weather and available setup capacity in mind. Check that the selected team-car and supplies choices are feasible.",
      "Road-stage consumables use team-wide per-rider allocations (1–10 bidons, 0–4 gels, 0–2 nutrition packs). A saved plan commits stock; actual use is processed with the race. A jersey shortage does not block participation. Jackets are selected for the whole team and automatically enabled in qualifying rain or cold weather. Time-trial supply controls are disabled.",
      "Check Stage stock check and Stage Supply Effects. Fast Purchase can replenish missing stock for an editable road-stage plan without saving or changing the draft. Check refreshed availability, then save the stage separately.",
      "Save each stage separately. A change to one stage does not save another. Check the last-saved timestamp and readiness warnings; saved does not necessarily mean complete.",
      "Stage Plans normally lock three in-game hours before stage start. Check the actual lock displayed for your event and finish changes earlier.",
      "A Sport Director suggestion is a starting point, not a guaranteed optimal plan. Review the proposed tactics and resources before saving.",
      "When U23 Head Coach automation is enabled, the coach generates eligible plans stage by stage and they are view-only. Switch back to manual Sport Director planning if you need to edit them, subject to the lock.",
      "Prepare future stages early but adjust the next available plan after a previous result, especially when riders are fatigued or the GC situation changes."
    ],
    "relatedLinks": [
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Supply limits, effects and Fast Purchase",
        "to": "/dashboard/manual?section=race-supplies-deep"
      }
    ]
  },
  {
    "id": "stage-roles-deep",
    "category": "Race Preparation",
    "title": "Stage Roles — Giving Every Rider a Job",
    "subtitle": "Choose a leader, specialists and helpers for the actual stage objective.",
    "overview": "A role describes the rider's responsibility; phase commands tell the rider how to carry it out. Choose roles and instructions together.",
    "details": [
      "Team Leader (GC): protect a rider capable of finishing high in the general classification. Use helpers to keep the leader sheltered; avoid making the leader chase every early attack.",
      "Sprinter: choose a fast finisher for suitable flat finishes. Preserve energy early and provide a sprint train and lead-out when the route and team allow it.",
      "Climber: choose a strong uphill rider for mountain finishes or mountain-classification objectives. A climber may need support before the decisive climb; do not spend all their energy on early work.",
      "Helper / Domestique: protect teammates, control pace or chase when needed. A low personal finishing position may be an acceptable result if the helper has supported the leader.",
      "Breakaway Rider: choose a rider with endurance and terrain suitability to try to enter a move. Pair the role with suitable phase instructions; the role is not a guaranteed attack or successful escape.",
      "Breakaway Chaser: use a strong, available worker to help close a threatening gap. Avoid assigning the protected leader to repeated pursuit work if teammates can do it.",
      "Free Role: gives a rider no fixed team duty. Useful when you lack a clear specialist objective; less suitable when you need every available helper to support one leader.",
      "Time-trial roles are used on appropriate stages. Prioritize time-trial ability and a sustainable pacing plan instead of road-race breakaway or sprint instructions.",
      "Review fatigue, health, morale and sharpness before assigning roles. A fresh specialist can be a better choice than a tired rider with a higher Overall."
    ]
  },
  {
    "id": "stage-readiness-deep",
    "category": "Race Preparation",
    "title": "Stage Plan Readiness and Lock State",
    "subtitle": "How to read green/yellow/orange/red/gray preparation states.",
    "overview": "Readiness is a summary of whether Stage Plans exist and are usable. It is designed to warn managers before the deadline instead of letting an incomplete plan fail silently.",
    "facts": [
      { "label": "Checks", "value": "Saved plans, usable plans, missing plans, empty plans, supplies, tactical completeness" },
      { "label": "Locking", "value": "Editing becomes unavailable after relevant deadline / race state" },
      { "label": "Recommended action", "value": "Readiness panel can tell the manager what must be fixed" }
    ],
    "details": [
      "Green generally represents a ready/complete state.",
      "Yellow/orange indicate warnings or partial preparation that deserves attention.",
      "Red means preparation is not usable or a critical requirement is missing.",
      "Gray can represent a stage that is not yet relevant, unavailable or already locked depending on page state.",
      "A plan can contain rider roles but still fail readiness if supplies or another required block is missing.",
      "When editing is locked, the manager must accept the finalized stored plan."
    ],
    "tips": [
      "Aim for all stages to show a usable readiness state before the final deadline."
    ]
  },
  {
    "id": "sport-director-deep",
    "category": "Race Preparation",
    "title": "Individual Phase Commands and Tactical Advice",
    "subtitle": "Understand when to spend energy and when to save it.",
    "overview": "Road stages have four planning phases. The available commands differ in the final phase. Set instructions before the Stage Plan locks; this guide does not promise live mid-race control.",
    "details": [
      "Follow Stage Role: the default. Use when the assigned role and team plan already express what you want; it avoids unnecessary overrides.",
      "Protect Leader: assign helpers to support the protected rider through positioning and exposure. It costs the helper effort; do not ask every rider to protect if another job is essential.",
      "Stay Near Front: useful before decisive climbs, technical sections or a finish where positioning matters. It can cost more energy than sitting sheltered.",
      "Conserve Energy: useful for a sprinter or GC leader early in a stage, or a tired rider who needs to finish. Avoid using it for a helper who must actively close a dangerous gap.",
      "Control Tempo: use workers to maintain a purposeful peloton pace and discourage moves. It consumes energy and is not the same as an all-out chase.",
      "Chase Breakaway: use when an escape threatens your team's objective. Assign suitable workers rather than your protected finisher; chasing a harmless move can waste energy.",
      "Attack: attempt to create a gap during an eligible phase. Choose terrain and a rider suited to the move; repeated attacks can leave the rider without energy for the finish.",
      "Join Breakaway: attempt to follow or bridge to a move. Use a suitable endurance rider when the team benefits from being represented ahead; success is not guaranteed.",
      "Avoid Risks: favors safety over aggressive moves and point contests. Useful for tired riders or when protecting a valuable finish; it does not eliminate incident risk.",
      "In the final phase, Sprint Train Rider helps maintain pace and position, Lead-out Rider supports the final launch, and Final Sprint targets the finish when a sprint is available. Preserve the sprinter earlier; both train and lead-out instructions currently use the same lead-out action.",
      "Fight for Sprint Points and Fight for KOM Points are visible phase choices, but their current command mapping uses a neutral fallback. Do not interpret the labels as guaranteed direct control over point awards.",
      "For time trials, choose Balanced Pace for a safe even effort, Fast Start for suitable short efforts, Negative Split for controlled early pacing and a stronger finish, or All-out Time Trial when the risk of exhaustion is acceptable.",
      "Individual time-trial pacing options include Follow Team Plan, Controlled, Steady, Hard and Maximum Effort. Higher effort trades energy and fatigue for speed; avoid maximum effort throughout a long time trial with a weak or tired rider.",
      "Use Sport Director suggestions as a starting point. Review every role, phase and resource against your goal, then save the selected stage. Advice is not a guarantee of success."
    ]
  },

  {
    "id": "ranking-tiers-deep",
    "category": "Rankings and Statistics",
    "title": "Competition Pyramid — Tiers and Geographic Divisions",
    "subtitle": "Understand the senior pathway and the separate development competitions.",
    "overview": "The senior competition pyramid has four tiers, with increasingly regional divisions toward the bottom. Promotion and relegation connect these tiers; choosing an unrelated division on Team Ranking does not change your club's competition.",
    "facts": [
      {
        "label": "Tier 1",
        "value": "WorldTeam — 1 division"
      },
      {
        "label": "Tier 2",
        "value": "ProTeam West and East — 2 divisions"
      },
      {
        "label": "Tier 3",
        "value": "Continental Europe, America, Asia, Africa, Oceania — 5 divisions"
      },
      {
        "label": "Tier 4",
        "value": "Amateur — 12 regional divisions"
      }
    ],
    "details": [
      "WorldTeam is the highest senior tier. The configured structure targets 25 clubs. ProTeam West and East and the five Continental divisions have configured capacities of 20–25 clubs; actual occupancy can differ during a season or structural balancing.",
      "Continental Europe and America feed the ProTeam West pathway. Continental Asia, Africa and Oceania feed ProTeam East. Geography determines the applicable pathway, not the manager's choice of ranking filter.",
      "The four European Amateur divisions are Western Europe, Central Europe, Southern & Balkan Europe and Northern & Eastern Europe. They feed Continental Europe.",
      "North America and South America feed Continental America. West & North Africa and Central & South Africa feed Continental Africa.",
      "West & Central Asia, South Asia and East & Southeast Asia feed Continental Asia. Amateur Oceania feeds Continental Oceania. Amateur regions have no fixed upper capacity in the published competition structure.",
      "The club's country determines its geographic division mapping when applicable. Read the actual competition on the club profile after a transition; season transitions also account for division balancing and inactive clubs.",
      "A Developing Team competes separately from its parent club, subject to its own sporting eligibility and a Continental maximum tier in the transition rules. Its points and promotion are not senior club points or a means of moving the parent team up.",
      "The U16 Youth Academy has its own World, Continental West/East and Regional competition structure. National Association teams also compete separately and technical national-team identities are excluded from normal club promotion and senior rankings."
    ],
    "tips": [
      "Set your objective according to the promotion and relegation rules of your own division.",
      "Do not confuse a rider's movement from U23 to First Squad with the promotion of an entire club."
    ],
    "relatedLinks": [
      {
        "label": "Open Team Ranking",
        "to": "/dashboard/team-ranking"
      },
      {
        "label": "Promotion and relegation",
        "to": "/dashboard/manual?section=promotion-relegation-deep"
      },
      {
        "label": "Developing Team",
        "to": "/dashboard/manual?section=developing-team-deep"
      },
      {
        "label": "Youth racing",
        "to": "/dashboard/manual?section=youth-racing-development"
      },
      {
        "label": "National competitions",
        "to": "/dashboard/manual?section=national-association-world-nations"
      }
    ]
  },
  {
    "id": "promotion-relegation-deep",
    "category": "Rankings and Statistics",
    "title": "Promotion, Playoffs, Relegation and Season Transition",
    "subtitle": "Know the target finishing position and what actually happens at rollover.",
    "overview": "Direct promotion and playoff qualification are different outcomes. A position in a coloured zone during the season is not final until the game closes the standings and applies the official competition transition.",
    "facts": [
      {
        "label": "WorldTeam",
        "value": "Bottom 5 relegated"
      },
      {
        "label": "ProTeam West and East",
        "value": "Each winner direct; 2nd–4th playoff; bottom 5 down"
      },
      {
        "label": "Continental divisions",
        "value": "Each winner direct; 2nd–4th playoff; relegation varies by division"
      },
      {
        "label": "Amateur Europe",
        "value": "Each winner direct; 2nd–3rd playoff"
      },
      {
        "label": "Amateur America, Africa and Asia",
        "value": "Each winner direct; 2nd–4th playoff"
      },
      {
        "label": "Amateur Oceania",
        "value": "Top 3 directly promoted"
      }
    ],
    "details": [
      "WorldTeam has five relegation places. ProTeam West and East each send the winner directly upward, with positions two to four entering the World promotion playoff pool. The configured pool provides three further promotion places, making five in total across the two ProTeam divisions.",
      "Each Continental division winner has a direct promotion place. Positions two to four enter the relevant Pro playoff pool. Continental Europe and America feed Pro West, with three additional playoff places in the configured structure. Continental Asia, Africa and Oceania feed Pro East, with two additional playoff places.",
      "Continental Europe and Asia show six relegation places each; America and Africa five each; Oceania three. Relegated clubs move toward the geographically appropriate Amateur competition, subject to the official transition and structural balance.",
      "For Amateur Europe, the four division champions move directly upward and ranks two and three from each division form the playoff pool for two further places. For America and Africa, two champions move directly and ranks two through four form a pool for three further places in each region. Asia has three direct champions and three further playoff places. Amateur Oceania has three direct places and no promotion playoff.",
      "The playoff comparison table uses eligible teams' points to show possible promotions. The official season transition determines the final movement. Do not assume a playoff requires manually entering a special race or that every blue row is promoted. Consult the final movement outcome and current season rules.",
      "Final standings consider active status, international points and the tie-break order. For example, an active club with zero points still ranks above an inactive club; two active teams tied on points are compared by completed races before reputation. Check the actual rank rather than calculating promotion from points alone.",
      "At season rollover the game archives the previous standings, processes promotion and relegation, inactive clubs and division balancing, then resets current-season club points. Historical achievements and race results are distinct from the fresh season standings. A projected division movement can change through eligibility or balancing checks.",
      "Season transition also processes contracts, retirements, sponsors, race calendar, development teams, youth and national competitions, and financial/reward rules. Review the new squad, contract expiries, sponsors, balance, calendar and confirmed competition before planning races in the new season.",
      "Promotion is not the same as restarting your team. Do not assume that normal promotion automatically grants new starter cash, higher rider skills or a replacement squad. The special guest-conversion placement process is separate from sporting promotion.",
      "If you are near the promotion or relegation boundary, target suitable scoring opportunities while maintaining fitness and a sustainable budget. A race application or an unfinished race is not a confirmed points award. Wait for finalized results and the official standings."
    ],
    "tips": [
      "A blue playoff position is an opportunity, not a confirmed promotion.",
      "Use official end-of-season movement results rather than the earlier preview as confirmation."
    ],
    "relatedLinks": [
      {
        "label": "Open Team Ranking",
        "to": "/dashboard/team-ranking"
      },
      {
        "label": "Competition divisions",
        "to": "/dashboard/manual?section=ranking-tiers-deep"
      },
      {
        "label": "Finance planning",
        "to": "/dashboard/manual?section=finance-health-deep"
      },
      {
        "label": "Contracts",
        "to": "/dashboard/manual?section=contracts-renewals-release"
      },
      {
        "label": "Sponsors",
        "to": "/dashboard/manual?section=sponsors-deep"
      },
      {
        "label": "Season calendar",
        "to": "/dashboard/manual?section=season-calendar-deep"
      }
    ]
  },
  {
    "id": "statistics-deep",
    "category": "Rankings and Statistics",
    "title": "Statistics — Points, Specialist Classifications and History",
    "subtitle": "Interpret team and rider performance without confusing different points systems.",
    "overview": "The statistics page brings together official team and rider scoring and previous season history. The data helps you identify trends and specialists; it is not a substitute for checking current rider skills, condition and eligibility.",
    "facts": [
      {
        "label": "Team international points",
        "value": "Eligible ranking-point awards credited to the team"
      },
      {
        "label": "Rider international points",
        "value": "Individual ranking-point awards"
      },
      {
        "label": "Sprint and climbing",
        "value": "Separate classification statistics"
      },
      {
        "label": "Owned-rider monthly history",
        "value": "Premium, last 12 in-game months"
      }
    ],
    "details": [
      "Teams > Current compares team international points for the current season. Teams > History uses archived results and snapshots from completed seasons. Keep the season filter consistent when comparing clubs or championships.",
      "Team awards and rider awards are separate ledger amounts; do not simply add the rider table and assume that is the official team score. The team ranking ledger records awards by race and award source, such as one-day results, stage finishes, leader days and final GC.",
      "Rider Rankings lists recorded individual season points. Rider Breakdown helps identify riders who have scored sprint or climbing points. A sprint specialist can have a high sprint total without leading international points, and the same applies to a climber.",
      "Interpret classifications in context: finishing and intermediate sprint points and mountain points are separate from international ranking awards. A strong result in one category does not automatically award identical points in another. Check the actual race classification and official result.",
      "Use rider age, role, race programme, health and accessible profile information to understand performance. A rider with many starts may have more points than one with fewer opportunities; high scoring does not by itself prove a better rider for your next race.",
      "For eligible owned riders, the Premium monthly points chart uses the last twelve in-game months, including the current month. The updated history calculation reads completed race ranking awards and sprint/climbing point ledgers, including months with zero awards. This rolling history is not the same as the current-season standings.",
      "For a transfer candidate, use Statistics to shortlist riders and scouting to resolve unknown attributes or potential. Do not treat visible points as a precise Overall rating, or a missing private statistic as zero.",
      "Historical standings and past winners represent completed seasons, while current standings can still change. If an awarded result appears missing, check the event's completion state, season and classification before reporting a discrepancy."
    ],
    "tips": [
      "Compare riders in similar race types and time periods.",
      "Use the current-season standings for promotion decisions, not a rolling twelve-month rider chart."
    ],
    "relatedLinks": [
      {
        "label": "Open Statistics",
        "to": "/dashboard/statistics"
      },
      {
        "label": "Open Team Ranking",
        "to": "/dashboard/team-ranking"
      },
      {
        "label": "Rider development monitoring",
        "to": "/dashboard/manual?section=rider-development-monitoring"
      },
      {
        "label": "Scouting reports",
        "to": "/dashboard/manual?section=scouting-deep"
      },
      {
        "label": "Promotion and relegation",
        "to": "/dashboard/manual?section=promotion-relegation-deep"
      }
    ]
  },
  {
    "id": "transfer-list-deep",
    "category": "Transfers and Scouting",
    "title": "Transfer List — Buying and Selling Riders",
    "subtitle": "The selling club and the rider must both agree.",
    "overview": "Transfer-listed riders are attached to a club. Agreeing the purchase price and agreeing the rider's employment contract are separate negotiations. Do not treat a successful club offer as a completed signing.",
    "facts": [
      {
        "label": "First agreement",
        "value": "Transfer fee with selling club"
      },
      {
        "label": "Second agreement",
        "value": "Rider salary, duration and other contract terms"
      },
      {
        "label": "Cost",
        "value": "Transfer fee plus applicable upfront costs and wages"
      }
    ],
    "details": [
      "Use Transfer List to find a suitable rider. Read the listing, asking price and expiry information before bidding. A market value is a comparison aid, not a promise that another club will accept that amount.",
      "Open the rider profile and scout if important abilities are unknown. Check the rider's existing salary and relevant race skills where visible. A climber with strong endurance may be worth more to your mountain programme than a rider with a higher Overall but unsuitable attributes.",
      "Submit a fee offer to the selling club. The club may accept, reject or counter; use the actual response and listing or negotiation expiry. If the club agrees, proceed to the rider-contract stage and review the separate package requirements.",
      "A rider can reject your contract even when the seller accepts the fee. Check preferred duration, minimum/expected salary when shown, signing bonus, agent fee and competitive tier. Do not assume a large transfer fee improves the rider's personal contract offer.",
      "For your financial plan, add the agreed transfer fee to the rider's upfront contract costs and estimated wages. Check available cash and the available roster place before final confirmation. Use the final transaction and roster status to establish that the signing is complete.",
      "If you want to sell your own rider, open their owned profile and use the transfer-list action. Review the asking price, active listing and incoming offers. Listing is not an immediate sale and you should not count expected proceeds as cash already received.",
      "If your sporting plans change, review the active listing and use Cancel Listing when permitted. Do not confuse withdrawing a listing with releasing a rider from their contract. Read the available actions and any restriction on the profile."
    ],
    "tips": [
      "Check both the selling club and rider negotiations before committing additional money elsewhere.",
      "A replacement may be more expensive than retaining an existing useful rider."
    ],
    "relatedLinks": [
      {
        "label": "Open Transfers",
        "to": "/dashboard/transfers"
      },
      {
        "label": "Rider contract negotiations",
        "to": "/dashboard/manual?section=transfer-negotiation-deep"
      },
      {
        "label": "Scouting",
        "to": "/dashboard/manual?section=scouting-deep"
      },
      {
        "label": "Renewal and release",
        "to": "/dashboard/manual?section=contracts-renewals-release"
      }
    ]
  },
  {
    "id": "free-agents-deep",
    "category": "Transfers and Scouting",
    "title": "Free Agents — Signing Without a Transfer Fee",
    "subtitle": "Avoid a club-to-club fee, but budget for a complete contract.",
    "overview": "A free agent can be signed without a normal transfer payment to a selling club. The rider still needs an acceptable employment package and your club must be able to complete the signing.",
    "facts": [
      {
        "label": "Contract length",
        "value": "1–5 in-game seasons"
      },
      {
        "label": "Market-based reference bonus",
        "value": "10% of market value"
      },
      {
        "label": "Market-based reference agent fee",
        "value": "15% of market value"
      }
    ],
    "details": [
      "Open Free Agents, compare riders who suit your needs and check their listing expiry. Scout a promising candidate if important attributes or potential are unknown. A free agent is not necessarily less capable than a transfer-listed rider.",
      "The package includes weekly salary, contract duration, signing bonus and agent fee. The current free-agent evaluation uses market-value references of 10% for signing bonus and 15% for agent fee. These are negotiable targets, not mandatory minimum fees; reducing them can make the offer less attractive.",
      "Salary must meet the rider's minimum for signing, and the length should suit the rider's preference. A bigger bonus cannot fix every salary, duration or sporting-tier issue. Review the predicted outcome before submitting.",
      "A submitted free-agent offer can return a counter or a message that the package is acceptable and signing can proceed. In the latter case, finish the signing confirmation; an acceptable package alone does not add the rider to your squad.",
      "The current free-agent submission code can impose a 12 real-hour lock after a counter. Check the displayed lock, remaining attempts and in-game expiry before planning another offer. Do not repeatedly submit poor offers.",
      "Example: a rider valued at 20,000 club cash has reference signing and agent amounts of 2,000 and 3,000. If the agreed salary is 300 per in-game week, the full 52-week wage estimate is 15,600 and the illustrative first-season commitment is 20,600 with those upfront amounts. The actual contract may start during a season; check its real dates and agreed amounts.",
      "A free agent can solve a short-term squad shortage or give a young prospect a development opportunity. Choose the length accordingly, and leave room for future renewals and wage expenses."
    ],
    "tips": [
      "Compare free-agent packages with transfer-listed alternatives using the same cost horizon.",
      "Do not assume the reference amounts must be paid or that zero upfront fees will always be accepted."
    ],
    "relatedLinks": [
      {
        "label": "Open Transfers",
        "to": "/dashboard/transfers"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Offer evaluation",
        "to": "/dashboard/manual?section=transfer-negotiation-deep"
      },
      {
        "label": "Development and potential",
        "to": "/dashboard/manual?section=rider-development-potential"
      }
    ]
  },
  {
    "id": "transfer-negotiation-deep",
    "category": "Transfers and Scouting",
    "title": "Transfer and Contract Negotiation — Build a Balanced Offer",
    "subtitle": "Understand salary, duration, signing costs, sporting fit and final confirmation.",
    "overview": "The negotiation preview evaluates the complete offer. The current contract logic rewards independent salary, duration, signing-bonus and agent-fee contributions, with diminishing returns on large financial offers. Sporting fit matters too.",
    "facts": [
      {
        "label": "Weekly wage",
        "value": "Recurring club cash expense"
      },
      {
        "label": "Signing bonus and agent fee",
        "value": "Separate negotiable upfront components"
      },
      {
        "label": "Acceptance preview",
        "value": "Very Low, Low, Moderate, High, Very High; predicted accept/counter/decline"
      }
    ],
    "details": [
      "Start with the expected and minimum salary where the interface provides them. The expected amount is a reference for attractiveness; the minimum is an important eligibility threshold. A high signing bonus cannot simply substitute for a salary below the minimum.",
      "Choose a duration between one and five in-game seasons. A contract matching the rider's preferred duration scores better; a very short or very long offer can trigger a counter even if the salary is generous. Read the proposed start and end dates.",
      "Signing bonus and agent fee are separate from the selling club's transfer fee. In transfer-contract evaluation they are optional, with no universal minimum; the preview uses reference anchors based on 3% and 4% of market value respectively (each at least 500). For free agents the reference percentages differ: 10% and 15%. Reference amounts are not fixed prices.",
      "The December contract-package revision gives bonus and fee their own contributions. Both provide diminishing additional benefit as they increase, so doubling an already high bonus need not double its value to the rider. A small increase in weekly salary does not automatically compensate for a weak upfront package.",
      "Club tier, rider ability, age and potential influence sporting fit. A strong young rider may be difficult to attract to a much lower tier even with good money. Some exceptional offers can overcome certain sporting barriers, but a hard-block warning or predicted decline is a reason to consider a more realistic target rather than overspend.",
      "Read the acceptance percentage, band, predicted outcome and reasons together. The percentage is a score-derived indicator, not a verified random probability or a guarantee. A predicted accept can still require a valid final signing, sufficient funds, roster capacity and an unexpired offer.",
      "Preview a change before submitting an actual offer. If salary is below minimum, fix that before increasing unrelated fees; if duration is the objection, change the length. A submitted offer can use an attempt, trigger a counter or close the negotiation. Check lock and expiry information instead of assuming unlimited retries.",
      "Estimate total cost as transfer fee + signing bonus + agent fee + weekly wages over the planned period. The financial intelligence preview uses 52 weeks per full season and multiplies by contract seasons for its wage estimate. It is not necessarily the exact remaining wage bill of a contract beginning mid-season.",
      "Example: a transfer fee of 30,000, signing bonus of 2,000, agent fee of 1,000 and weekly wage of 400 produces 33,000 upfront, 20,800 estimated full-season wages and 53,800 estimated first-season commitment. Two full seasons at that wage would give 41,600 in wages and 74,600 including the upfront costs. All numbers are illustrative club cash amounts.",
      "Do not finalize a deal until you can support the complete cost alongside existing expenses. After the final action, check the contract status, squad and finance transactions. An accepted selling-club fee or attractive preview is not proof of completion."
    ],
    "tips": [
      "Set your own spending ceiling before negotiating and keep a second candidate available.",
      "Use the displayed reasons, not a single headline acceptance percentage, to decide what to change."
    ],
    "relatedLinks": [
      {
        "label": "Open Transfers",
        "to": "/dashboard/transfers"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Free agent reference amounts",
        "to": "/dashboard/manual?section=free-agents-deep"
      },
      {
        "label": "Contract renewal and release",
        "to": "/dashboard/manual?section=contracts-renewals-release"
      }
    ]
  },
  {
    "id": "scouting-deep",
    "category": "Transfers and Scouting",
    "title": "Scouting — Reveal Rider Strengths and Reduce Uncertainty",
    "subtitle": "Choose a scout, check the cost and understand what a report can actually reveal.",
    "overview": "External rider profiles deliberately limit sensitive performance information. A scouting report reveals information according to its quality and contents; it is not automatically an exact or permanent measurement of every skill.",
    "facts": [
      {
        "label": "Start scouting",
        "value": "External rider profile → Choose Scout"
      },
      {
        "label": "Before confirming",
        "value": "Report quality, estimated in-game hours, available free reports and next Coin cost"
      },
      {
        "label": "Report list filters",
        "value": "All, New, Reviewed"
      }
    ],
    "details": [
      "Find a realistic candidate in Transfers and open their external profile. Check the public information first, such as age, specialty and visible contract or market details. Unscouted Overall, potential or attributes may be hidden or shown in limited form depending on the page.",
      "Choose Scout on the external profile. The scout picker shows eligible staff, report quality, estimated duration in in-game hours, free-report availability and the next report's Coin cost. Check all of these before confirming; do not assume every scouting task is free or instant.",
      "Select a scout who can start. Staff availability and activities such as an active course can prevent a new assignment. If the game reports a restriction, check the staff member and existing task rather than repeatedly starting another request.",
      "After starting, check the active task and expected completion. A started task is not yet a completed report. If a cost applies, it uses account Coins as displayed, rather than the club cash used for rider wages.",
      "Open Scouting to review completed reports. The list identifies the rider, scout, completion date and New/Reviewed status; open the profile for the report's detailed information. The report can contain Overall, potential, strengths, attribute information and notes.",
      "A report may contain exact values for some metrics and labels or ranges for others. Read the displayed precision instead of treating a range midpoint as an exact attribute. A stronger report can reduce uncertainty, but do not assume that merely having a report reveals every value precisely.",
      "Potential describes development prospects, not today's race ability or a guaranteed future Overall. Compare it with age, current specialist skills, training opportunities and the role you need. Different screens may summarize potential using descriptive labels; rely on the actual available evidence rather than assuming a label is a fixed future rating.",
      "Use scouting selectively. For example, when two affordable candidates have similar visible profiles, scout the one whose uncertain climbing or endurance would most influence your decision. If the report does not resolve that uncertainty, consider another report where available and worth its cost.",
      "A scouting report does not guarantee transfer acceptance, contract eligibility, a future race result or development. Check the market and negotiation separately."
    ],
    "tips": [
      "Review New reports regularly and open the rider profile before committing to a large offer.",
      "Check current report quality and cost in the picker; do not rely on a fixed universal price or duration."
    ],
    "relatedLinks": [
      {
        "label": "Open Scouting",
        "to": "/dashboard/scouting"
      },
      {
        "label": "Open Transfers",
        "to": "/dashboard/transfers"
      },
      {
        "label": "Rider development and potential",
        "to": "/dashboard/manual?section=rider-development-potential"
      },
      {
        "label": "Negotiation",
        "to": "/dashboard/manual?section=transfer-negotiation-deep"
      }
    ]
  },
  {
    "id": "staff-market-deep",
    "category": "Transfers and Scouting",
    "title": "Staff Market, Salaries and Contracts",
    "subtitle": "Recruit, retain and release staff responsibly.",
    "overview": "Use the Staff Market to find candidates and Staff to manage existing contracts. An affordable weekly salary matters as much as specialist quality.",
    "details": [
      "Filter candidates by the role you need. Compare relevant attributes, salary and role eligibility before making a decision.",
      "Check the offer and any immediate cost, then budget for recurring weekly wages. For example, an extra $2,000 weekly salary adds $8,000 over four paid weeks.",
      "For an existing employee, open the contract extension dialogue. Review the current salary, requested salary, minimum acceptable salary, willingness and reasons where displayed.",
      "The extension interface offers one or two seasons. A proposed salary is not an accepted extension until the game confirms the outcome.",
      "Before releasing an employee, review the compensation shown in the confirmation dialogue. Releasing staff is not a free way to remove wages; consider the cost and whether the role will need a replacement.",
      "Do not hire a candidate merely because a slot is open. Keep enough cash for existing wages, race costs and essential operations."
    ],
    "relatedLinks": [
      {
        "label": "Staff Market",
        "to": "/dashboard/transfers?tab=staff"
      },
      {
        "label": "Infrastructure",
        "to": "/dashboard/infrastructure"
      }
    ]
  },
  {
    "id": "finance-health-deep",
    "category": "Finance",
    "title": "Finance Health, Cashflow and Budget Planning",
    "subtitle": "Separate operating performance from cash movement and build a realistic reserve.",
    "overview": "Operating net income answers whether the selected period's operating income covers operating expenses. Cash balance also includes other movements such as borrowing and repaying debt. Both numbers matter when deciding whether the club can afford a commitment.",
    "facts": [
      {
        "label": "Operating net",
        "value": "Operating income minus operating expenses"
      },
      {
        "label": "Debt disbursement and principal repayment",
        "value": "Cash movements, not operating income/expense"
      },
      {
        "label": "Loan interest",
        "value": "Operating expense"
      }
    ],
    "details": [
      "Use the current balance for immediate affordability and operating cashflow for longer-term sustainability. The finance overview excludes emergency-loan disbursements from income and principal repayments from costs. Interest remains an expense.",
      "For example, assume your club receives 20,000 in ordinary income, pays 12,000 in operating expenses including interest, receives a 50,000 rescue loan and repays 10,000 principal. Operating net is +8,000 while cash increases by 48,000 from these movements. Borrowed money is not profit; the principal still has to be repaid.",
      "Sponsor guaranteed income is often a large one-off payment. Dividing it across the remaining weeks can help budgeting, but does not mean new cash arrives every week. Prize money and sponsor bonuses depend on actual sporting results, so do not treat them as guaranteed recurring income.",
      "Estimate weekly recurring wages from your riders and staff and check policies, travel and other known costs. Add non-recurring commitments such as agreed transfer payments, maintenance, construction and camps when they are due. Include upcoming tax adjustments and the full cash cost of emergency repayments, including principal.",
      "Example: if you have 60,000 cash, expect 8,000 in reliable income and need 24,000 for obligations over the next four in-game weeks, you have 44,000 projected cash before optional purchases. If your desired reserve is 25,000, the illustrative spending headroom is 19,000, not 60,000. Recheck the assumptions before spending.",
      "When available, the Premium financial simulator projects a baseline from the balance and weekly net and lets you add scenario income and costs over a selected horizon. It compares projected cash against a target reserve. Use it to compare a transfer, policy change or investment; changing a scenario does not carry out that purchase.",
      "If your forecast shows a shortfall, delay optional equipment or transfers, review costly policies and consider sustainable roster decisions. Do not reduce essential race supplies solely to make a chart look better; choose a race schedule the club can support.",
      "Review financial health after large income or expenditure and before payment dates. Compare season trends with individual statement entries to identify one-off events instead of extrapolating one unusual week."
    ],
    "tips": [
      "Budget conservatively: uncertain race income is upside, not a payment guarantee.",
      "Reserve enough cash for debt principal as well as normal operating expenses."
    ],
    "relatedLinks": [
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Open Overview",
        "to": "/dashboard/overview"
      },
      {
        "label": "Statement guide",
        "to": "/dashboard/manual?section=transactions-deep"
      },
      {
        "label": "Contract commitments",
        "to": "/dashboard/manual?section=transfer-negotiation-deep"
      },
      {
        "label": "Emergency repayment",
        "to": "/dashboard/manual?section=liquidation-deep"
      },
      {
        "label": "Sponsor payments",
        "to": "/dashboard/manual?section=sponsors-deep"
      }
    ]
  },
  {
    "id": "transactions-deep",
    "category": "Finance",
    "title": "Transactions and In-Game Statement History",
    "subtitle": "Trace a balance change to the actual financial event.",
    "overview": "The Transactions tab is the club's statement history. Use it to identify the financial event, its signed amount and game date before deciding whether the payment is expected.",
    "facts": [
      {
        "label": "Recent",
        "value": "Last 30 in-game days"
      },
      {
        "label": "Archive",
        "value": "Older entries grouped by month, within the previous six in-game months"
      },
      {
        "label": "Page size",
        "value": "20 entries per page"
      }
    ],
    "details": [
      "Open Finance > Transactions and choose Recent for the latest activity. If the event is older, open Archive and select the relevant in-game month. Use pagination when the month or recent window has more than twenty entries.",
      "Read the transaction label, amount, description and in-game date. The date represents the game's accounting event, not necessarily the real-world moment you logged in. Some legacy entries use a date fallback; check the description if the timestamp is unclear.",
      "A positive entry can be sponsor income, prize money, a sale, a refund or an emergency loan. A negative entry can be wages, tax, supplies, race costs, a purchase or repayment. The transaction type matters more than the sign alone.",
      "For a sponsor payment or race prize, check for a related tax-withholding entry. The gross income and the tax deduction can appear as separate statement rows. The difference is the cash retained from those entries.",
      "For an emergency instalment, look for separate principal repayment and interest transactions. The principal reduces outstanding debt; interest is a cost. Both reduce available cash, but only interest is part of operating expenses.",
      "Open available transaction details to see the explanation and related information. Compare the entries around the date with the relevant game page, for example equipment inventory after a purchase or contract records after signing.",
      "If the balance still does not make sense, record the game date, transaction label, amounts, related event and the club balance. Use the in-game support or bug-report route with those details instead of guessing that a payment was duplicated."
    ],
    "tips": [
      "Compare entries within the same game-date window.",
      "Use the season report for broader history rather than assuming the recent statement contains all past transactions."
    ],
    "relatedLinks": [
      {
        "label": "Open Transactions",
        "to": "/dashboard/finance?tab=transactions"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Tax statement",
        "to": "/dashboard/manual?section=tax-deep"
      },
      {
        "label": "Emergency loans",
        "to": "/dashboard/manual?section=liquidation-deep"
      }
    ]
  },
  {
    "id": "tax-deep",
    "category": "Finance",
    "title": "Tax, Withholding and Monthly Audits",
    "subtitle": "Understand gross taxable income, immediate deductions and later corrections.",
    "overview": "The game charges tax on transactions classified as taxable income. It is not a tax on every positive cash movement or on the club's cash balance. Tax withholding and monthly reconciliation are separate steps.",
    "facts": [
      {
        "label": "Displayed standard income tax rate",
        "value": "15%"
      },
      {
        "label": "Audit comparison",
        "value": "Expected tax versus tax already withheld"
      },
      {
        "label": "Audit statuses",
        "value": "OK, Adjusted, Refunded"
      }
    ],
    "details": [
      "Open Finance > Tax to review the current in-game month, taxable gross income, expected tax, withholding and adjustment. The screen displays a standard 15% rate. Expected tax is calculated at the applicable rate for each taxable transaction, rounded individually before the amounts are added together.",
      "Sponsor payments and race prizes can be taxable. Emergency loan cash is borrowing rather than ordinary earnings; do not assume every incoming payment is taxable. Use the Tax tab and actual statement for the applicable treatment of a particular transaction.",
      "Withholding deducts tax on qualifying income during the month. For example, an illustrative 20,000 taxable payment at 15% produces 3,000 tax and 17,000 cash after withholding, before other expenses or adjustments. Gross income and withholding are separate entries.",
      "The monthly audit compares total expected tax for the game month with tax already withheld. It attributes withholding to the source income's game date. If the amounts match, the audit is OK; no further correction is necessary.",
      "If expected tax is 3,000 but only 2,500 was withheld, an additional 500 is charged as a monthly adjustment. If 3,400 was withheld instead, the audit refunds 400. A refund is a correction, not new sponsor earnings.",
      "Review the tax statement and audit history to distinguish withholding, monthly adjustment and monthly refund. A negative adjustment represents extra tax due; a positive adjustment represents a refund in the audit calculation.",
      "Use the game's next-audit date and current tax position to plan cash. Keep funds available for possible corrections and do not assume an expected refund is already available. Where another eligible tax benefit or rebate appears, read its actual transaction rather than subtracting an assumed amount."
    ],
    "tips": [
      "Budget with net sponsor and prize income, not gross receipts alone.",
      "Check the monthly audit status before treating a tax difference as an error."
    ],
    "relatedLinks": [
      {
        "label": "Open Tax",
        "to": "/dashboard/finance?tab=tax"
      },
      {
        "label": "Open Transactions",
        "to": "/dashboard/finance?tab=transactions"
      },
      {
        "label": "Operating cashflow",
        "to": "/dashboard/manual?section=finance-health-deep"
      },
      {
        "label": "Sponsor payments",
        "to": "/dashboard/manual?section=sponsors-deep"
      }
    ]
  },
  {
    "id": "sponsors-deep",
    "category": "Finance",
    "title": "Main, Secondary and Technical Sponsors — Compare the Offers",
    "subtitle": "How seasonal slots, signing payments and remaining-season coverage work.",
    "overview": "A sponsorship offer covers the current season through its end. Main, secondary and technical sponsors serve different purposes, so compare like-for-like offers within each available category.",
    "facts": [
      {
        "label": "Main sponsor",
        "value": "1 active contract; guaranteed cash and possible objective rewards"
      },
      {
        "label": "Secondary sponsors",
        "value": "3 slots; guaranteed cash"
      },
      {
        "label": "Technical sponsor",
        "value": "1 active contract; cash and equipment support"
      }
    ],
    "details": [
      "Open Finance > Sponsors. Check which of the five seasonal sponsor positions are filled and review the offers for the remaining positions. If there are no available offers, check the page again after the normal offer refresh rather than expecting repeated clicks to generate unlimited choices.",
      "The Main Sponsor offer shows guaranteed money, the bonus pool, contract coverage and deal type. The guaranteed amount is credited at signing through the finance system; the bonus pool is conditional. The headline total is not the amount you can immediately spend.",
      "Secondary sponsors occupy up to three slots. Signing fills an available slot and pays the guaranteed amount immediately. The Monthly equivalent is the guaranteed amount expressed over its coverage period for comparison; it is not additional recurring income.",
      "A technical contract's total value is divided into cash paid now and an equipment support budget. Compare the category discounts and remaining fund as well as the cash. Choose the offer that helps your planned equipment purchases rather than the one with the largest headline value.",
      "Offers are for the current season and use remaining-season coverage and a proration factor. A late-season offer can be smaller than a full-season offer. Compare the displayed amounts already calculated for that offer; do not multiply them by twelve or apply the factor a second time.",
      "For example, a main offer with 80,000 guaranteed and a 20,000 bonus pool provides 80,000 gross at signing, not 100,000 available cash. If a secondary offer shows 12,000 guaranteed and a 2,000 monthly equivalent over six months, count 12,000 gross at signing, not 12,000 plus six further payments. These are illustrative amounts.",
      "Review all alternatives before using Sign Offer. Signing a main or technical sponsor closes competing offers of the same kind for that season; signing the third secondary sponsor closes other secondary offers. Do not expect to keep shopping for another active sponsor in an already-filled slot.",
      "After signing, check the signed contract, cash transaction, coverage and objective cards or technical support information. The finance system can apply tax to qualifying income, so use the ledger and actual balance rather than assuming gross receipts equal spendable cash.",
      "At season end, plan around the end of current contracts and equipment support. Review the next season's available offers when they become available; do not assume last season's income automatically repeats."
    ],
    "tips": [
      "For a new club, guaranteed cash is generally safer to budget than a high conditional bonus.",
      "Compare realistic objectives and future running costs before choosing a main sponsor."
    ],
    "relatedLinks": [
      {
        "label": "Open Sponsors",
        "to": "/dashboard/finance?tab=sponsors"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Objectives and naming rights",
        "to": "/dashboard/manual?section=sponsor-objectives-deep"
      },
      {
        "label": "Technical sponsor support",
        "to": "/dashboard/manual?section=technical-sponsor-deep"
      },
      {
        "label": "Tax guide",
        "to": "/dashboard/manual?section=tax-deep"
      }
    ]
  },
  {
    "id": "sponsor-objectives-deep",
    "category": "Finance",
    "title": "Sponsor Objectives and Naming Rights",
    "subtitle": "Understand race targets, bonus progress, payout status and branding commitments.",
    "overview": "Main sponsor objectives are conditional commercial rewards. Read the actual target and reward before signing. Naming rights are a separate commercial trade-off that affects the season's public club identity.",
    "facts": [
      {
        "label": "Objective status",
        "value": "Scheduled, Checked, Achieved, Missed, Paid"
      },
      {
        "label": "Eligible events",
        "value": "Club races; national-team and individual-only events excluded"
      },
      {
        "label": "Naming-rights offer uplift",
        "value": "Current preparation rule: 30–40% for guaranteed amount and bonus pool"
      }
    ],
    "details": [
      "Read the objective preview on the main sponsor offer. Objectives can require a race start, win, podium, top-five or top-ten finish, stage result, general classification result, or visibility across specified eligible races, markets or categories. Use the actual target and reward shown on the offer rather than assuming all sponsors ask for the same results.",
      "Understand which result counts. A stage win is not the same as winning the general classification; a podium means a top-three result, while a start objective is about participation. A visibility objective may count appearances in qualifying classifications or events, depending on its displayed requirement. Check the progress denominator and the exact target.",
      "Club sponsorship objectives exclude National Championships, World Road Championships, World Nations races and other national-team or individual-only events. A rider representing their country does not automatically fulfil the commercial objective of their club. Choose eligible club races instead.",
      "After signing, open the objective cards. For a specific race, use the race link or Show in Calendar to find the event and application deadline. Check eligibility, acceptance, route and roster before committing; a sponsor objective does not guarantee entry or override normal race rules.",
      "Schedule objectives realistically. If a sponsor requests a top-five mountain result, review your climbers, condition and race preparation before accepting. A different offer with an achievable start or visibility target may be a better fit for a developing team, even when its maximum bonus is lower.",
      "Scheduled means the objective is awaiting its relevant check or event; Checked can mean the check has occurred while the result is still pending. Achieved indicates the required result was recorded; Missed means it was not met. Paid means the payout is recorded. Do not treat Achieved as proof that the cash has already reached the club.",
      "The bonus pool is conditional and rewards may be divided across objectives. Read the actual per-objective amounts and progress; do not expect the whole pool for completing just one target. The system evaluates eligible results and processes rewards; check the finance transaction and payout state afterwards.",
      "A Standard main sponsor contract preserves the normal team name. A Naming Rights offer specifies a temporary season display name, which may be shown with the original club name in its history preview. The current offer preparation rule increases both guaranteed and bonus amounts by 30–40% relative to the corresponding prorated standard amounts; compare actual displayed offers rather than unrelated sponsor companies.",
      "For example, if the comparable standard package is 80,000 guaranteed and 20,000 bonus pool, a 35% naming-rights uplift would give 108,000 guaranteed and 27,000 conditional bonus pool. The extra guaranteed amount is 28,000, not the full extra headline value. Actual values can differ because of rounding and offer terms.",
      "While a naming-rights season identity is active, team name, primary colour and secondary colour changes are locked. The restriction is intended to last until the end of that season; review the displayed name and branding before signing. Do not accept solely for a larger payment if preserving your identity is important."
    ],
    "tips": [
      "Plan sponsor targets early but do not enter unsuitable races solely to pursue a bonus.",
      "Check Paid status and the finance ledger before spending expected bonus income."
    ],
    "relatedLinks": [
      {
        "label": "Open Sponsors",
        "to": "/dashboard/finance?tab=sponsors"
      },
      {
        "label": "Sponsor types and payments",
        "to": "/dashboard/manual?section=sponsors-deep"
      },
      {
        "label": "Race calendar",
        "to": "/dashboard/manual?section=race-calendar-deep"
      },
      {
        "label": "Race preparation",
        "to": "/dashboard/manual?section=race-preparation"
      },
      {
        "label": "Club identity",
        "to": "/dashboard/manual?section=club-identity"
      }
    ]
  },
  {
    "id": "team-policies-deep",
    "category": "Finance",
    "title": "Team Policies and Operations — Costs and Travel Choices",
    "subtitle": "Balance rider and staff support against recurring and trip-specific costs.",
    "overview": "Policies define the operating standard of the team. Unlike purchasing a vehicle or constructing a building, a policy can change future recurring or trip-related costs. Use the actual estimates and benefits before saving a change.",
    "facts": [
      {
        "label": "Trip operations",
        "value": "Flights, accommodation, ground transport, logistics, staff travel accommodation"
      },
      {
        "label": "Club policies",
        "value": "Housing, nutrition, recovery, staff equipment, rider and staff bonuses"
      },
      {
        "label": "Budget information",
        "value": "Weekly/monthly estimates, last-month actual costs, upcoming trip forecasts"
      }
    ],
    "details": [
      "Open Finance > Team Policies & Operations. Review the current options, benefits, charging timing and cost estimate before changing a setting. Some options can have separate access requirements; check the available choices in the UI.",
      "Travel policies affect trip spending and may contribute support or comfort to the team. Compare flight, accommodation, ground transport and logistics options in the context of upcoming races or camps. The cheapest option may be adequate for one trip, while better recovery support may be useful for a demanding tour.",
      "Housing, nutrition and recovery can affect ongoing rider support and costs. Better standards are not free and do not replace appropriate workload management. Staff equipment and bonuses can also create additional obligations.",
      "A completed Team Residential Campus waives eligible home-base accommodation for the club, but race and training camp hotels remain chargeable. Include its monthly maintenance in the comparison; do not assume all travel costs disappear.",
      "Rider and staff bonus policies can create expenses under their selected conditions. Check whether a cost is recurring, trip-based or conditional rather than treating every policy estimate as a one-time purchase.",
      "Use the estimates and upcoming trip forecasts to compare a proposed policy change against the cash reserve. For example, an extra 2,000 every in-game week costs about 8,000 over four weeks before other expenses. Save only after reviewing the projected cost and actual benefit.",
      "After saving, monitor actual costs in Finance Transactions and the last-month summary. If the club cannot meet obligations, prioritize sustainable policies and race participation before optional upgrades."
    ],
    "tips": [
      "Change policies gradually and reassess their effect on the budget.",
      "A high-support policy is useful only when the club can maintain its costs."
    ],
    "relatedLinks": [
      {
        "label": "Open Team Policies",
        "to": "/dashboard/finance?tab=teamPoliciesOperations"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Residential Campus and facilities",
        "to": "/dashboard/manual?section=facilities-overview-deep"
      },
      {
        "label": "Race support",
        "to": "/dashboard/manual?section=race-preparation-bonuses-deep"
      },
      {
        "label": "Finance health",
        "to": "/dashboard/manual?section=finance-health-deep"
      }
    ]
  },
  {
    "id": "liquidation-deep",
    "category": "Finance",
    "title": "Emergency Loans, Repayments and Liquidation — Detailed Guide",
    "subtitle": "Understand the repayment schedule, rescue limit and restart consequences.",
    "overview": "Emergency loans are issued automatically when the game cannot cover an eligible mandatory obligation and a rescue remains. The loan is immediately a debt and has scheduled cash repayments.",
    "facts": [
      {
        "label": "Standard principal",
        "value": "50,000 club cash per rescue"
      },
      {
        "label": "Weekly payment",
        "value": "10,000 principal + 5,000 interest = 15,000"
      },
      {
        "label": "Standard payment schedule",
        "value": "Five weekly instalments; 75,000 total"
      },
      {
        "label": "Lifetime rescues",
        "value": "3 in the same club lifecycle"
      }
    ],
    "details": [
      "Check Overview > Emergency Debt Health for rescues used, outstanding principal, next repayment and liquidation risk. The rescue loan transaction identifies the reason, amount and due dates. The first due date is determined by the game and subsequent instalments are seven in-game days apart.",
      "A standard rescue starts with 50,000 outstanding principal. Each successful normal weekly payment reduces that principal by 10,000 and charges another 5,000 interest. After five payments the principal is zero and total paid is 75,000, including 25,000 interest. Read the actual due schedule rather than counting real-world calendar weeks.",
      "Loan disbursement is not operating income and principal repayment is not operating expense, but both affect cash. Interest is an operating expense. The statement separates disbursement, principal and interest so you can reconcile debt and available cash.",
      "If you have two standard active loans whose repayments fall in the same week, their combined scheduled payment can be 30,000. With three, it can be 45,000. These are illustrative overlapping full instalments; check each loan's actual remaining schedule.",
      "Repayments themselves are mandatory obligations. If there is not enough cash for a due payment, the funding system may issue another rescue if capacity remains. A large uncovered mandatory cost can consume multiple rescues in one funding attempt.",
      "The lifetime counter is not reset when a loan is repaid during the same club lifecycle. Once all three are used, another mandatory payment that cannot be covered can liquidate the club. The third rescue alone does not immediately close a club that can still meet its obligations.",
      "After a rescue, inspect weekly rider and staff wages, travel, policies and other commitments. Delay optional purchases and avoid signing more contracts until you have a plan for normal operating costs plus every due repayment. Only count actual guaranteed or received income when deciding whether mandatory payments can be covered.",
      "A liquidated club is blocked from normal gameplay and shows a Club Liquidated screen. Account-level Coins and the user account are separate. Read the reason and available actions before deciding what to do next.",
      "Restart Team is implemented in the current screen: it opens a confirmation dialog requiring RESTART and submits the restart request. Where the server permits and completes it, the flow preserves the club identity and competition while resetting sporting and financial progression, including points, riders, staff, sponsorships, equipment and infrastructure as described by the dialog. Do not assume approval if the server reports a restriction.",
      "Create New Club is a different route to club creation. Neither choice should be treated as a reversible way to recover the old sporting state. Check the confirmation details and successful result before assuming the club has been restarted."
    ],
    "tips": [
      "Protect the cash needed for repayments even when the operating cashflow chart is positive.",
      "If restart is unavailable or fails, use the displayed reason and contact support instead of trying repeated destructive actions."
    ],
    "relatedLinks": [
      {
        "label": "Open Overview",
        "to": "/dashboard/overview"
      },
      {
        "label": "Open Finance",
        "to": "/dashboard/finance"
      },
      {
        "label": "Open Transactions",
        "to": "/dashboard/finance?tab=transactions"
      },
      {
        "label": "Finance health and budget planning",
        "to": "/dashboard/manual?section=finance-health-deep"
      },
      {
        "label": "Transactions",
        "to": "/dashboard/manual?section=transactions-deep"
      }
    ]
  },

  {
    "id": "faq-application-blocked",
    "category": "FAQ",
    "title": "FAQ: Why can’t I apply for a race?",
    "subtitle": "Check the application window, eligibility and existing entry.",
    "overview": "A missing or disabled application action does not necessarily mean a technical problem.",
    "details": [
      "Check the in-game date and the race's application status. A race can be scheduled in the future but already closed for applications.",
      "Check your club's eligibility and the race category. National championships, World Road Championship events and national-association selections have separate entry rules and may be watch-only for your club.",
      "Check whether the club has already applied or been accepted. Do not submit a second application while an existing entry is active.",
      "An active, completed, archived or cancelled race is not open to ordinary new entries. If a previous application was withdrawn, reapplying still depends on the available action and server eligibility.",
      "If the application preview or confirmation returns a restriction, read the message and resolve that condition. If the displayed dates and status appear inconsistent, report the race and game date rather than repeatedly submitting."
    ],
    "relatedLinks": [
      {
        "label": "Calendar",
        "to": "/dashboard/calendar"
      },
      {
        "label": "Report a reproducible problem",
        "to": "/dashboard/manual?section=contact-forum-support"
      }
    ]
  },
  {
    "id": "faq-accepted-not-ready",
    "category": "FAQ",
    "title": "FAQ: My team was accepted. Why is the race not ready?",
    "subtitle": "Find the missing preparation step.",
    "overview": "Acceptance, draft saving, submission and stage readiness are separate statuses.",
    "details": [
      "Check whether Race Plan is open and whether your saved package has actually been submitted.",
      "Refresh the quote and resolve blocking rider-count, medical availability, overlapping resource or other validation errors. Review warnings before confirming.",
      "Once submitted, open Stage Plans. Save each applicable stage and check readiness, available supplies and the stage lock time.",
      "For automatic U23 plans, check whether the coach is selected and the first eligible plan was generated. A submitted race package is not proof that automation succeeded.",
      "If a deadline has passed, inspect the resulting status and notifications rather than repeatedly attempting a locked edit. Automatic finalization has its own eligibility rules."
    ],
    "relatedLinks": [
      {
        "label": "Race Preparation",
        "to": "/dashboard/race-preparation"
      },
      {
        "label": "Report a reproducible problem",
        "to": "/dashboard/manual?section=contact-forum-support"
      }
    ]
  },
  {
    "id": "faq-rider-underperformed",
    "category": "FAQ",
    "title": "Why Did My Strong Rider Underperform?",
    "subtitle": "Diagnose the result before changing your squad.",
    "overview": "Judge the rider against the assigned job and the circumstances of the race, not only their Overall or finishing position.",
    "details": [
      "Check the route against the rider's specialist attributes. A strong sprinter may lose contact on a mountain stage, while a climber may lack the final speed needed on a flat finish.",
      "Check pre-race condition if recorded: fatigue, health, morale and sharpness. Post-race fatigue is not the same as starting fatigue.",
      "Review the saved Stage Plan. A domestique may have spent energy protecting a leader, a chaser may have closed gaps and a breakaway rider may have pursued points. A poor individual finish can still accompany a successful team objective.",
      "Inspect the equipment, supplies and support used. Missing or unsuitable resources can contribute to inefficiency, but they are not the only explanation for a poor result.",
      "Use available replay and official results to identify when contact was lost, whether a move was caught, or whether an incident occurred. Check DNS or DNF reasons when shown.",
      "For example, if a sprinter repeatedly reaches the finish with little energy, consider reducing early work and improving support before replacing the rider. If a GC leader loses time on climbs, review climbing ability, fatigue and protection.",
      "Look for patterns across comparable races before making expensive transfers or training changes. Report reproducible discrepancies between official results, point records and replay rather than assuming a surprising result is automatically a bug."
    ],
    "relatedLinks": [
      {
        "label": "Rider attributes",
        "to": "/dashboard/manual?section=rider-skills-deep"
      },
      {
        "label": "Condition and selection",
        "to": "/dashboard/manual?section=rider-profile-skills"
      },
      {
        "label": "Stage roles",
        "to": "/dashboard/manual?section=stage-roles-deep"
      },
      {
        "label": "Race results and replay",
        "to": "/dashboard/manual?section=replay-results-deep"
      },
      {
        "label": "Report a reproducible problem",
        "to": "/dashboard/manual?section=contact-forum-support"
      }
    ]
  },
  {
    "id": "faq-money",
    "category": "FAQ",
    "title": "FAQ: Where did my club money go?",
    "subtitle": "Check the statement and upcoming obligations before assuming a bug.",
    "overview": "A balance decrease can come from several independent systems. The quickest way to identify it is to compare the finance statement with the actual game date and event.",
    "details": [
      "Open Finance > Transactions and locate negative entries around the date of the change. Use Archive if the event is older than the recent window.",
      "Check rider and staff wage payments, race travel, policies, equipment, infrastructure, training camps and transfers. Recurring costs can continue even if you have made no manual purchases that day.",
      "If you received sponsorship or race income, compare its gross amount with a related tax-withholding entry. Check Tax for monthly adjustment or refund.",
      "If you have an emergency loan, look for principal and interest separately. Both reduce cash; interest is the operating cost. Check the next repayment and remaining rescues in Overview.",
      "A large balance from a new rescue or seasonal sponsor payment does not mean the club can afford new spending every week. Use Finance Health and reserve enough for upcoming obligations.",
      "If you cannot explain the change after checking the relevant records, send support the in-game date, transaction amounts, labels and related event."
    ],
    "relatedLinks": [
      {
        "label": "Open Transactions",
        "to": "/dashboard/finance?tab=transactions"
      },
      {
        "label": "Open Tax",
        "to": "/dashboard/finance?tab=tax"
      },
      {
        "label": "Emergency loans",
        "to": "/dashboard/manual?section=liquidation-deep"
      },
      {
        "label": "Finance health",
        "to": "/dashboard/manual?section=finance-health-deep"
      },
      {
        "label": "Report a reproducible problem",
        "to": "/dashboard/manual?section=contact-forum-support"
      }
    ]
  },
  {
    "id": "faq-equipment",
    "category": "FAQ",
    "title": "FAQ: Why can’t I use, repair or sell an equipment item?",
    "subtitle": "Check status, condition and available quantity.",
    "overview": "Owning a model does not mean every copy is available for a particular race or maintenance action.",
    "details": [
      "If a preset cannot equip enough riders, check which of its six categories has the fewest available copies. A model may already be committed to another plan, including a Developing Team race.",
      "If Repair is unavailable, check the item status and condition. Repair is offered to eligible Ready or Worn items at 90% condition or lower, not to assigned items or items already under maintenance.",
      "If Sell or Discard is unavailable, check for assignment, maintenance or another action restriction. Review the sale quote before deciding to discard an unwanted item.",
      "If the Stage stock check shows missing supplies, use Fast Purchase for the current editable road-stage plan or open Race Supplies to buy a reserve. Purchases do not automatically save the plan."
    ],
    "tips": [
      "Leave spare usable equipment before starting important maintenance."
    ],
    "relatedLinks": [
      {
        "label": "Open Inventory",
        "to": "/dashboard/equipment?tab=inventory"
      },
      {
        "label": "Setup capacity",
        "to": "/dashboard/manual?section=equipment-caps-deep"
      },
      {
        "label": "Fast Purchase and supplies",
        "to": "/dashboard/manual?section=race-supplies-deep"
      },
      {
        "label": "Report a reproducible problem",
        "to": "/dashboard/manual?section=contact-forum-support"
      }
    ]
  },
  {
    "id": "faq-staff-hiring",
    "category": "FAQ",
    "title": "FAQ: Why can’t I hire this staff member?",
    "subtitle": "Check eligibility before changing the offer.",
    "overview": "Hiring depends on the club's role capacity, access requirements and financial conditions.",
    "details": [
      "Check Staff for the role's available slots and any displayed lock reason.",
      "If capacity is full, review the indicated facility upgrade. Some roles need paid Premium and an active Developing Team or renewed Youth Academy access.",
      "The U16 Academy does not require infrastructure for initial activation; do not build a facility solely to unlock its initial staff.",
      "If the role is eligible, review the contract offer and immediate and recurring costs. Do not repeatedly raise salary to overcome a capacity or access restriction."
    ],
    "relatedLinks": [
      {
        "label": "Staff Market",
        "to": "/dashboard/transfers?tab=staff"
      },
      {
        "label": "Infrastructure",
        "to": "/dashboard/infrastructure"
      },
      {
        "label": "Report a reproducible problem",
        "to": "/dashboard/manual?section=contact-forum-support"
      }
    ]
  },

  {
    "id": "national-ranking-championships",
    "category": "National Competitions",
    "title": "National Ranking, National Championships and World Road Championship",
    "subtitle": "Individual nationality-based competitions, invitations, qualification, duty and titles.",
    "overview": "Individual championships are different from World Nations. Riders compete for their own nationality, even when their employer is a foreign club. The club manager handles participation decisions and the permitted individual preparation; the organizer handles the event and its standardized support.",
    "facts": [
      {
        "label": "National Ranking",
        "value": "Nationality-based sporting order, frozen for the championship edition at its specified date"
      },
      {
        "label": "National Championship",
        "value": "Individual race with qualification when required and a country champion"
      },
      {
        "label": "World Road Championship",
        "value": "Separate individual champions event"
      },
      {
        "label": "Race costs",
        "value": "Organizer covered; not ordinary club-sponsored racing"
      }
    ],
    "details": [
      "Start on National Ranking. A rider's nationality determines their national eligibility, not the country of their employer. The live ranking can change with eligible results. Once the edition's ranking freeze occurs, later results do not change the frozen order used for that field.",
      "Check the edition information for the country's schedule, route, freeze date, invitation deadlines and qualification format. Countries may race at different times. National Championship routes must meet country and route eligibility rules; a country without a suitable route can have an inactive or missing-route edition. Do not interpret that state as a scheduled race with missing participants.",
      "Qualification depends on the eligible field and edition rules. If the field fits, an edition may proceed directly to the final; larger fields can require qualification heats, with ranked riders seeded across them. Read the actual projected field, direct qualifiers if listed, heat assignments and qualifying places on National Ranking rather than assuming a fixed field or that a high-ranked rider always bypasses qualification.",
      "When your rider receives a participation invitation, open it and check the event, duty dates and decision deadline. Accepting allows the rider to compete; refusing removes the rider from the relevant selection and can reduce morale according to the displayed rule. Pending decisions can be resolved automatically at the deadline. Answer deliberately rather than relying on a default.",
      "An accepted invitation can reserve the rider for national duty, making them unavailable for conflicting club races. The rider's health, fatigue and sharpness still matter. Check the duty window and rider condition before accepting or planning another event.",
      "If qualification is required, the rider races individually in the assigned heat. After results are processed, qualifying riders may need a separate final participation decision; riders who do not advance do not gain that final obligation. Read the actual final deadline even if you already accepted the qualifying race. A permitted withdrawal can carry the final-refusal morale consequence.",
      "Use National Duty and the linked Race Preparation for accepted riders. National Championships do not use club team orders or an Association coach's team strategy. Where the controls are enabled, prepare your managed rider's individual equipment and tactics, including time-trial setup when relevant. Organizer-owned staff, support, consumables and calculations remain restricted.",
      "The organizer provides standardized race support; normal club entry, travel and operational costs do not apply. This is not a way to earn ordinary club sponsor-objective credit: national and individual-only events are excluded from club sponsorship targets. Standardized support does not reset real rider fitness or guarantee a result.",
      "Check the qualification result, final start list and official final result as the edition progresses. Winning the final earns the National Champion title. The National Champion and the season's National Ranking leader are separate achievements, and the historical winner can be reviewed in the championship history.",
      "The World Road Championship Grand Finale is another individual competition that can invite eligible National Champions. Follow its expected field and invitation rather than assuming every national winner has a confirmed start. The invitation has its own acceptance decision and duty window; refusal can carry a different morale penalty. Health and availability checks still apply.",
      "The World Road Championship uses organizer-covered race operations and awards the individual world title. It does not replace the national ranking or the team-based World Nations competition. Where National Duty displays a Stage Plan deadline, respect the actual lock time; the national Stage Plan normally locks three in-game hours before stage start.",
      "Practical routine: check notifications, answer invitations, protect the rider's calendar, prepare the allowed controls, then review official results and any next-stage invitation. If a race or duty appears inconsistent, record the country, rider, edition and game date for support; do not make a duplicate registration."
    ],
    "tips": [
      "Do not confuse an invitation, acceptance, qualification and a confirmed final start; each is a different state.",
      "Never plan a conflicting club race for a rider on confirmed national duty.",
      "A National Championship winner, National Ranking leader and World Road Champion are different individual achievements."
    ],
    "relatedLinks": [
      {
        "label": "Open National Ranking",
        "to": "/dashboard/national-ranking"
      },
      {
        "label": "Open National Duty",
        "to": "/dashboard/national-ranking?tab=duty"
      },
      {
        "label": "National Championship history",
        "to": "/dashboard/national-ranking?tab=history"
      },
      {
        "label": "National Associations and World Nations",
        "to": "/dashboard/manual?section=national-association-world-nations"
      },
      {
        "label": "Race preparation",
        "to": "/dashboard/manual?section=race-preparation"
      },
      {
        "label": "Sponsor eligibility",
        "to": "/dashboard/manual?section=sponsor-objectives-deep"
      }
    ]
  },
  {
    "id": "national-association-world-nations",
    "category": "National Competitions",
    "title": "National Associations and World Nations — Membership, Elections and Racing",
    "subtitle": "How managers form and renew an Association, elect a coach and compete as a national team.",
    "overview": "World Nations is a team-based international competition for eligible National Associations. It is not the individual National Championship. Ordinary Association members participate in governance and respond to their riders' call-ups; the elected National Coach prepares the national squad and race lineups.",
    "facts": [
      {
        "label": "Activation",
        "value": "Eligible member threshold plus collective Coin contribution target displayed in Association"
      },
      {
        "label": "Election",
        "value": "One vote per active member per round; seven-day runoffs for tied leaders"
      },
      {
        "label": "Squad and lineup",
        "value": "10 riders per selection cycle; exactly 7 riders per race day"
      },
      {
        "label": "Call-up window",
        "value": "Invitations open 14 in-game days before the target event"
      },
      {
        "label": "World Nations format",
        "value": "Team Time Trial, Flat Road Race, Hilly/Mountain Road Race; points-based"
      }
    ],
    "details": [
      "Open National Association to create or join the organization of your eligible main club's country. The Association is a cooperative national organization, not a second club. Only eligible active main-club members count toward activation; AI and technical national-team clubs are not ordinary member clubs. A change to club eligibility or country can affect membership.",
      "The Association screen shows the minimum eligible members, current count, activation target and remaining contribution. A forming Association becomes active when the applicable membership and Coin requirements are met. Contribute only the amount you intend to use: these are account Coins, not ordinary club cash. Use the displayed requirements, since they are configurable.",
      "Activation contributions do not create ownership, extra votes, guaranteed rider selection or a race-performance advantage. There is no spendable National Treasury for purchasing stronger race support. Organizer-covered national race operations are separate from membership funding.",
      "Once legitimately activated, an Association retains its established identity; a later member-count change does not by itself remove it from an already-established World Nations structure. For future seasons, check its renewal window, next-season contribution target and deadline. Renew through the Association's contribution controls; an unrenewed Association can lose future-season access.",
      "Open Elections when the Association is active. Eligible members can register a candidature with their name and manifesto during the registration phase, then members vote during the voting phase. Each active member has one final vote per round. If leaders tie, only the tied leaders continue through seven-in-game-day runoff rounds until a unique winner is chosen.",
      "The active National Coach has coach-only squad, lineup and strategy permissions. Election timing and the coach term are displayed; a vacancy or resignation can trigger a replacement election. Becoming coach does not automatically reserve a squad place for one of the coach's own riders. Members can follow progress without having sporting edit permissions.",
      "Association branding can include a national logo and jersey with the flag as the fallback identity. The national-team kit applies to Association competition, not automatically to individual National Championships. Review the current branding controls and permissions.",
      "World Nations entry and group formation are handled by the system for eligible Associations. No ordinary club race application is needed. The field is determined at the relevant season lock. Associations activating later may have to wait for the next eligible cycle. Season 1 has a special launch/field-lock schedule; use the current edition rather than applying those historical dates to all seasons.",
      "The tournament may use qualification groups and a World Final according to the eligible field. The group structure targets up to 16 finalists; World Nations displays the actual round, group size and number advancing. A new qualifying round or final can open a fresh squad-selection cycle.",
      "A group host supplies three suitable routes from its country: Team Time Trial, Flat Road Race and Hilly/Mountain Road Race. Host assignment is a presentation and logistical role, not an automatic performance bonus. Check the event and host details before planning; scheduling aims to avoid conflicting national duties.",
      "As National Coach, open Squad and choose ten eligible riders for the next competition cycle. Compare nationality, role, ranking, age, health, fatigue, core skills and race schedule. Selection scores and discipline-specific sub-scores are planning comparisons, not hidden engine bonuses. Build for all three disciplines, not only the road finish.",
      "A saved provisional squad is a draft and does not send call-ups. Invitations open 14 in-game days before the target event. When the window opens, lock the ten riders to send invitations to their responsible clubs. Check the displayed response and final-confirmation dates.",
      "Club managers respond to national call-ups by the stated deadline. No response becomes automatic acceptance under the squad rules. Explicit declines open only those places for replacement; accepted and pending riders remain fixed. Replace declined places, send new invitations as permitted, then confirm the final ten after all ten places are accepted or auto-accepted.",
      "Select exactly seven of the confirmed ten for each race day. A confirmed ten-rider squad is not yet a race start list. Read the permitted lineup-change limit when rotating riders between days. The national lineup rule locks selection three in-game days before the event; use the actual deadline on the page and submit before it closes.",
      "Check the event lineup and actual start list after submission. Health and rider-availability validation still apply before participant synchronization; a confirmed lineup may wait for the required riders to become available. Do not assume a missing start-list rider is solved by creating another selection. Review the status, duty and availability.",
      "Open Race Preparation for each national event. The coach can prepare the confirmed lineup's permitted equipment, roles, individual tactics and time-trial settings where relevant. National Team staff selection and manually purchased race supplies are not ordinary club controls; the organizer provides the allowed package and car allocation. The Stage Plan strategy lock is three in-game hours before the stage start, distinct from the earlier lineup lock.",
      "Day 1 is Team Time Trial: the nation scores according to its team placing. Day 2 is a Flat Road Race and Day 3 a Hilly/Mountain Road Race. On each road day only the three highest-scoring riders from a nation count toward its nation score. Use the current points table rather than adding race times or assuming all seven riders score.",
      "Overall ranking is points-based. If nations tie on points, the displayed order is most race wins, most podium finishes, better TTT placing, then the best-placed rider on Day 3. After the three race days the group standings determine advancement according to the displayed rule. The World Final crowns the champion nation.",
      "For example, the coach can select strong time trialists and dependable support riders for Day 1, sprinters and flat specialists for Day 2, and climbers with endurance for Day 3. Keep enough versatile riders in the ten-rider squad to cover all three days and respect the allowed lineup changes. Avoid overusing a fatigued specialist just because their Overall is high.",
      "Ordinary members should monitor activation or renewal, elections, team chat and rider invitations. The coach should monitor the selection cycle, call-up responses, replacements, seven-rider lineups, Stage Plan deadlines and results. The Association's history records national achievements. Report a missed lifecycle step using the country, round, event and game date."
    ],
    "tips": [
      "Draft early, but send invitations only when the game opens the window.",
      "Protect the lineup deadline and the separate Stage Plan deadline; they are not interchangeable.",
      "Contributions support Association activation or renewal, not additional voting rights or faster riders."
    ],
    "relatedLinks": [
      {
        "label": "Open National Association",
        "to": "/dashboard/national-association"
      },
      {
        "label": "Open National Team Squad",
        "to": "/dashboard/national-association/squad"
      },
      {
        "label": "Open Elections",
        "to": "/dashboard/national-association/elections"
      },
      {
        "label": "Open World Nations",
        "to": "/dashboard/world-nations"
      },
      {
        "label": "Open National Ranking",
        "to": "/dashboard/national-ranking"
      },
      {
        "label": "Individual championships",
        "to": "/dashboard/manual?section=national-ranking-championships"
      },
      {
        "label": "Race preparation",
        "to": "/dashboard/manual?section=race-preparation"
      }
    ]
  },
  {
    "id": "youth-academy",
    "category": "Riders",
    "title": "Youth Academy (U16) — Getting Started",
    "subtitle": "Open a youth programme, fund it responsibly and build a pathway to senior racing.",
    "overview": "The Youth Academy is a separate programme for discovering and developing young riders before they join professional cycling. It is an optional paid Premium service. Unlike the Developing Team, it has its own youth riders, competition system, staff responsibilities and operating budget.",
    "facts": [
      {
        "label": "Unlock",
        "value": "90 in-game days after main club creation; paid Premium"
      },
      {
        "label": "Activation and renewal",
        "value": "50 coins each"
      },
      {
        "label": "Capacity",
        "value": "16 youth riders"
      },
      {
        "label": "Starting package",
        "value": "Six local riders, Youth Academy Director and U16 Head Coach"
      },
      {
        "label": "Infrastructure prerequisite",
        "value": "None"
      }
    ],
    "details": [
      "Open Youth Academy from the game menu when your main club has completed 90 in-game days. A paid Premium subscription is required; the free Premium trial is only a preview. The activation fee is 50 coins, separate from the cash budget you choose for the academy.",
      "The academy begins with six local riders and two included staff members, the Youth Academy Director and U16 Head Coach. It can hold up to sixteen youth riders. Infrastructure can improve development, recovery and operating efficiency but does not increase this roster limit.",
      "The Overview tab shows current funds, roster places, rider readiness and fatigue, recent development, staff coverage, scouting reach and race information. Use it to decide which areas need attention before opening the specialist tabs.",
      "Decide what you want from the programme. A useful academy helps young riders develop and eventually gives your Developing Team a supply of prospects. Winning youth races can be valuable, but results alone do not tell you which riders will become useful professionals.",
      "Budget for rider support, staff, equipment, racing and scouting. The initial cash allocation comes from your senior club, so an academy can be a poor investment if the senior team is struggling to meet its existing obligations.",
      "Renewal costs 50 coins per in-game season and requires paid Premium. Review the auto-renew setting, coin balance and subscription before rollover. If paid Premium lapses during a renewed season, normal management becomes read-only; limited graduation decisions remain possible during the regular movement windows.",
      "If you do not renew at season rollover, the academy closes and remaining academy and graduating riders are released. Youth staff contracts are also affected by closure. Historical records are retained, but reactivation does not promise to return the same roster. Review pending graduations before allowing access to end."
    ],
    "tips": [
      "Do not activate solely because you have reached the unlock date. Make sure your senior club can fund the academy and that you have a plan for its future graduates."
    ],
    "relatedLinks": [
      {
        "label": "Open Youth Academy",
        "to": "/dashboard/youth-academy"
      },
      {
        "label": "Youth scouting and recruitment",
        "to": "/dashboard/manual?section=youth-scouting-recruitment"
      },
      {
        "label": "Youth staff and finances",
        "to": "/dashboard/manual?section=youth-budget-responsibilities"
      },
      {
        "label": "Youth racing and development",
        "to": "/dashboard/manual?section=youth-racing-development"
      },
      {
        "label": "Age-16 graduation",
        "to": "/dashboard/manual?section=youth-graduation"
      }
    ]
  },
  {
    "id": "youth-scouting-recruitment",
    "category": "Riders",
    "title": "Youth Scouting and Recruitment",
    "subtitle": "Find prospects, interpret assessments and make affordable recruitment offers.",
    "overview": "A Youth Scout helps discover riders who may be worth developing. Scouting reach determines where the scout searches; staff quality and the available candidate pool influence the reports. Exact hidden Potential is not shown.",
    "facts": [
      {
        "label": "Youth Scout",
        "value": "Optional; maximum one"
      },
      {
        "label": "Weekly searches",
        "value": "One free, up to three additional coin searches"
      },
      {
        "label": "Additional search prices",
        "value": "Local 2, Regional 5, Continental 8, Worldwide 12 coins"
      }
    ],
    "details": [
      "Hire a Youth Scout through Staff before running active prospect searches. Review expertise, experience and efficiency. Better scouts can produce more useful reports and more reports per search, but cannot guarantee an Exceptional prospect.",
      "Open Scouting and review the programme and its geographic reach. Local searches focus on your own country; wider programmes extend the search area. The programme's seasonal cash commitment is separate from coins spent on extra searches. Check the programme choices and quoted cost actually available in your academy before committing money.",
      "Run free weekly search first. You can buy up to three extra searches in the same in-game week. Each additional search costs 2 coins for Local, 5 for Regional, 8 for Continental or 12 for Worldwide. There is a maximum of four searches in total per week.",
      "Open scouting reports and unfinished recruitment work are visible for the current game week. Monday resets the weekly allowance and expires old open reports. Complete important negotiations before the reset; do not assume an old report remains available for sixty days just because a date is stored in the system.",
      "Talent assessment bands are Limited, Promising, Very Promising and Exceptional. They are estimates, not precise skill ceilings. Read assessment confidence, observed strengths, age, profile and relocation difficulty together. A promising rider who suits your plans may be more useful than a highly rated prospect whose costs are excessive.",
      "The ordinary weekly search currently discovers unattached prospects. Do not expect it to find riders from other academies automatically. Where a separate direct scouting or approach action is available, an attached rider may require the existing academy's agreement and the rider or family's acceptance.",
      "An offer can include weekly stipend, accommodation support and, for attached riders, one-time development compensation. Compare recurring support with the funds available throughout the season, not only the initial cost. An unattached rider does not require academy compensation.",
      "Check the offer status. An academy rejection and a rider or family rejection are different: one concerns the academy agreement and the other the rider's decision. Improve an offer only if the expected benefit justifies the cost. A signed prospect joins the roster immediately, subject to available capacity.",
      "Recruitment and negotiations can remain with you or be delegated to the Youth Academy Director. If both are delegated, set minimum assessment, maximum stipend, maximum compensation and free-slot safeguards before allowing automatic offers."
    ],
    "tips": [
      "Use the free search before buying extra searches. Keep room for promising prospects rather than filling all sixteen places immediately.",
      "A larger geographic search budget is not a guarantee of higher Potential."
    ],
    "relatedLinks": [
      {
        "label": "Open Youth Academy Scouting",
        "to": "/dashboard/youth-academy?tab=scouting"
      },
      {
        "label": "Youth staff and finances",
        "to": "/dashboard/manual?section=youth-budget-responsibilities"
      },
      {
        "label": "Youth Academy activation",
        "to": "/dashboard/manual?section=youth-academy"
      }
    ]
  },
  {
    "id": "youth-budget-responsibilities",
    "category": "Riders",
    "title": "Youth Academy Staff, Budget and Responsibilities",
    "subtitle": "Manage everyday operations without losing control of costs.",
    "overview": "The academy has a separate cash fund and its own staff duties. You can delegate routine decisions, but you remain responsible for setting sensible limits and monitoring spending.",
    "details": [
      "The Budget tab separates the original season allocation from current funds, spent money, commitments and available money. The original allocation is historical; current funds can change because of race income and transfers. Available money is what remains after spending and commitments.",
      "Use Adjust Academy budget to deliberately transfer cash between the senior team and Youth Academy. A senior-to-youth transfer reduces senior cash; a youth-to-senior transfer is restricted to money that is not already spent or committed. Race prize income stays in the academy automatically.",
      "Allow for weekly rider support and staff payroll before buying equipment or expanding scouting. Also reserve funds for accommodation, courses, race supplies, travel and event costs. The 50-coin access payment does not cover these expenses.",
      "The Youth Academy Director handles management and recruitment-related decisions where delegated, and can support equipment purchasing. The U16 Head Coach influences training, development, readiness and racing decisions. The optional Youth Scout supports prospect discovery and assessment. Staff quality matters, but no employee guarantees a result.",
      "Open Responsibilities to choose who handles recruitment, negotiations, training, race participation, race squad selection, camps and equipment. Save or confirm assignments as required. Automatic recruitment needs suitable limits and the relevant delegation settings; it is not permission to spend without restrictions.",
      "Staff courses can temporarily remove a person's normal support. Check the staff availability and temporary responsibility handover. The manager can take over, or an available staff member may cover an eligible duty at reduced effectiveness. The original assignment can resume when the staff member returns.",
      "Equipment & Assets contains separate youth inventory, market, transport assets and race supplies. The youth catalogue uses eligible lower-tier equipment. Buy what the academy actually needs, not a second copy of everything owned by the senior team.",
      "If equipment purchasing is delegated, the Director can fill missing eligible categories within available funds. Configure race setups for the relevant terrain, check condition and supplies, and consider transport availability before race entry. Assets and consumables are funded from academy cash.",
      "Facilities can improve relevant development, recovery and cost efficiency. They do not unlock additional youth roster places. Review Infrastructure before investing, and avoid spending on buildings simply because the academy is new."
    ],
    "tips": [
      "Look at available funds after commitments before approving a purchase or expanding the scouting programme."
    ],
    "relatedLinks": [
      {
        "label": "Open Youth Academy Budget",
        "to": "/dashboard/youth-academy?tab=budget"
      },
      {
        "label": "Open Staff",
        "to": "/dashboard/staff"
      },
      {
        "label": "Open Infrastructure",
        "to": "/dashboard/infrastructure"
      },
      {
        "label": "Youth scouting and recruitment",
        "to": "/dashboard/manual?section=youth-scouting-recruitment"
      }
    ]
  },
  {
    "id": "youth-racing-development",
    "category": "Riders",
    "title": "Youth Racing and Rider Development",
    "subtitle": "Build a balanced race calendar and understand youth competition.",
    "overview": "Youth races provide competitive experience and development opportunities. They are separate from professional races and use results-only simulation rather than live commands or a race replay.",
    "details": [
      "Use Youth Riders to review attributes, profile, Talent assessment, Development focus, Readiness, fatigue and support agreement. Readiness is current preparedness, while attributes and assessment describe different aspects of longer-term ability. Review the recent development form on Overview rather than relying on a single result.",
      "Choose development priorities that match each rider's role and allow recovery. The U16 Head Coach can manage the training philosophy when that responsibility is delegated. Repeated racing without adequate rest is not a substitute for useful development.",
      "Open Calendar and select the in-game month. All races shows the broader schedule; My Academy opportunities narrows it to relevant events. Check invitations, applications, eligibility, response deadlines and estimated costs rather than assuming every listed event is open to your academy.",
      "Approve or update the monthly race plan. The plan limits participation and spending by class and gives the coach a framework for entry decisions when race participation is delegated. Check the calendar again if the budget or roster changes.",
      "Select eligible riders and a Conservative, Balanced or Aggressive race strategy where you manage lineups yourself. A coach can select the lineup and strategy when that responsibility is delegated. Youth racing normally covers ages 12–15 under the current U16 age rule; the event eligibility checks also consider readiness, fatigue and rolling start limits.",
      "Different academy squads can enter overlapping events, but the same rider cannot be selected for overlapping races. Rotate riders so that useful racing opportunities are not limited to the strongest group. Do not enter a rider just because a lineup place is empty.",
      "World Class, Continental West and East, and Regional divisions form the academy competition hierarchy. Academy standings use team race results, while rider rankings are separate. Check Rankings for current standings and competition class. The season-transition logic ranks places two through four in each Continental group in the promotion playoff comparison, with the top two advancing alongside the two group champions; World Class's bottom four are relegated.",
      "Regional winners can advance to their mapped Continental group. Check your division and current standings before planning promotion goals. Regional division counts and exact competition allocations should be read from the current competition system rather than assumed from an older season.",
      "Race prize money earned by the academy stays in its own budget. Review results and subsequent condition, and judge whether an event provided worthwhile experience relative to its costs and workload. Do not rely on winnings to fund essential weekly obligations."
    ],
    "tips": [
      "Choose suitable events for younger riders, rotate lineups and check fatigue after each race."
    ],
    "relatedLinks": [
      {
        "label": "Open Youth Calendar",
        "to": "/dashboard/youth-academy?tab=calendar"
      },
      {
        "label": "Open Youth Rankings",
        "to": "/dashboard/youth-academy?tab=rankings"
      },
      {
        "label": "Youth Academy staff and budget",
        "to": "/dashboard/manual?section=youth-budget-responsibilities"
      },
      {
        "label": "Age-16 graduation",
        "to": "/dashboard/manual?section=youth-graduation"
      }
    ]
  },
  {
    "id": "youth-graduation",
    "category": "Riders",
    "title": "Age-16 Graduation and the Developing Team",
    "subtitle": "Choose a pathway before a young rider leaves the academy.",
    "overview": "A youth rider approaching age 16 needs a plan for the next stage of their career. Graduation is not a direct automatic promotion to the First Squad. Make room in your Developing Team or decide whether the rider should leave.",
    "facts": [
      {
        "label": "Graduation age",
        "value": "16"
      },
      {
        "label": "Temporary pathway",
        "value": "30 in-game days"
      },
      {
        "label": "Developing Team route",
        "value": "Active seasonal U23 access and free roster place"
      }
    ],
    "details": [
      "Open the graduation decisions when a rider becomes eligible at age 16. Review their profile and assessment, the current status of your Developing Team and its free roster places before making a decision.",
      "Move to Developing Team creates the professional rider and places them in your active U23 team if there is space. You need an active Developing Team for the current season and a free place within its ten-rider capacity. Graduation also creates a professional contract and salary commitment.",
      "Choose 30-day Youth Graduate pathway if you need more time to arrange the next step. This temporary route provides thirty in-game days to complete the Developing Team move. It is not a permanent extension to the youth roster or a guarantee of later placement.",
      "If the pathway expires without a completed move, the rider becomes a professional Free Agent. Release to Free Agents is also an explicit option when you decide not to retain the rider. Do not expect automatic transfer into the First Squad.",
      "Paid Premium expiration normally makes academy management read-only. For an already renewed season, graduation decisions can still be made during the normal January, April, July and October movement windows, on days 1–14. Check your access and the graduation deadline rather than assuming the grace period lasts indefinitely.",
      "Example: a promising rider reaches age 16 while your Developing Team is full. Review the U23 roster before the graduation deadline. You can use the temporary pathway if appropriate, but must actually create a free place and complete the move before it expires. Otherwise the rider becomes a Free Agent.",
      "Plan for graduation before spending on more recruitment. The U23 team unlocks earlier than the academy, but still needs paid Premium and seasonal renewal. Keeping a suitable pathway open for graduates is part of managing the academy's long-term costs and purpose."
    ],
    "tips": [
      "Review upcoming birthdays and U23 capacity regularly. Do not wait until a graduation deadline to discover that the Developing Team is full."
    ],
    "relatedLinks": [
      {
        "label": "Open Youth Academy",
        "to": "/dashboard/youth-academy"
      },
      {
        "label": "Open Developing Team",
        "to": "/dashboard/developing-team"
      },
      {
        "label": "Developing Team activation and renewal",
        "to": "/dashboard/manual?section=developing-team"
      },
      {
        "label": "Developing Team roster and movement",
        "to": "/dashboard/manual?section=developing-team-deep"
      }
    ]
  }
]
