import 'package:flutter/widgets.dart';

import '../access/plans.dart';

/// UI labels in English and Malayalam. Course content keeps its own
/// language; only the app's own words switch here.
class T {
  const T(this.lang);
  final String lang;

  static T of(BuildContext context) => TScope.maybeOf(context) ?? const T('en');

  bool get ml => lang == 'ml';
  String _(String en, String ml) => this.ml ? ml : en;

  String get today => _('Today', 'ഇന്ന്');
  String get showAnswer => _('Show answer', 'ഉത്തരം കാണുക');
  String get thinkFirst => _('Think of the answer first…', 'ആദ്യം ഉത്തരം മനസ്സിൽ ആലോചിക്കൂ…');
  String get nextStep => _('Next step', 'അടുത്ത ഘട്ടം');
  String get explain => _('Explain', 'വിശദീകരണം');
  String get hideExplain => _('Hide explanation', 'വിശദീകരണം മറയ്ക്കുക');
  String get continueLabel => _('Continue', 'തുടരുക');
  String get why => _('Why', 'എന്തുകൊണ്ട്');
  String get answer => _('Answer', 'ഉത്തരം');
  String get simpler => _("Here's the simple version", 'ലളിതമായി പറഞ്ഞാൽ');
  String get comesBack => _('This card comes back soon.', 'ഈ കാർഡ് വൈകാതെ വീണ്ടും വരും.');
  String get solveOnPaper => _('Solve it on paper first.', 'ആദ്യം പേപ്പറിൽ ചെയ്തു നോക്കൂ.');
  String get showWorking => _('Show the working', 'ചെയ്യുന്ന വിധം കാണുക');
  String get quickCheck => _('Quick check', 'ചെറിയൊരു പരിശോധന');
  String get toughOne => _('Tough one — read the reason first', 'പ്രയാസമുള്ളത് — ആദ്യം കാരണം വായിക്കൂ');
  String get summary => _('Summary', 'ചുരുക്കം');
  String get keyPoints => _('Key points', 'പ്രധാന കാര്യങ്ങൾ');
  String get sittingSaved => _('Your sitting is saved — come back anytime.', 'നിങ്ങളുടെ പഠനം സേവ് ചെയ്തു — എപ്പോൾ വേണമെങ്കിലും തിരികെ വരാം.');
  String steps(int n) => _('$n steps', '$n ഘട്ടങ്ങൾ');
  String stepOf(int i, int n) => _('Step $i of $n', 'ഘട്ടം $i / $n');
  String cardOf(int i, int n) => _('$i of $n', '$i / $n');
  String quota(int done, int total) => _('Today $done/$total', 'ഇന്ന് $done/$total');
  String minLeft(int m) => _('about $m min left', 'ഏകദേശം $m മിനിറ്റ് ബാക്കി');
  String next(String t) => _('next $t', 'അടുത്തത് $t');
  String daysLeft(int d) => _('$d days to the exam', 'പരീക്ഷയ്ക്ക് $d ദിവസം');

  String get startSitting => _('Start', 'തുടങ്ങാം');
  String get startNow => _('Start now', 'ഇപ്പോൾ തുടങ്ങാം');
  String readyTitle(int n) => _('$n cards ready', '$n കാർഡുകൾ തയ്യാർ');
  String readyBody(int min) => _('About $min minutes. One card at a time.', 'ഏകദേശം $min മിനിറ്റ്. ഒരു സമയം ഒരു കാർഡ്.');
  String get welcomeBack => _("Welcome back! Let's start with 5 quick ones.", 'തിരികെ സ്വാഗതം! 5 എണ്ണം കൊണ്ട് തുടങ്ങാം.');
  String get sittingDone => _('Sitting done', 'ഈ സെറ്റ് കഴിഞ്ഞു');
  String nextSittingAt(String t) => _('Next sitting at $t.', 'അടുത്ത സെറ്റ് $t-ന്.');
  String get quotaComplete => _('Quota complete 🎉', 'ഇന്നത്തെ പഠനം പൂർത്തിയായി 🎉');
  String get quotaCompleteBody => _('Spacing is what makes it stick. See you tomorrow.', 'ഇടവേളകളാണ് ഓർമ്മ ഉറപ്പിക്കുന്നത്. നാളെ കാണാം.');
  String wantMore(String t) => _('Want more? Next set opens at $t.', 'കൂടുതൽ വേണോ? അടുത്ത സെറ്റ് $t-ന് തുറക്കും.');
  String get bonusOpen => _('A bonus set is open now.', 'ഒരു ബോണസ് സെറ്റ് ഇപ്പോൾ തുറന്നിട്ടുണ്ട്.');
  String get startBonus => _('Start bonus set', 'ബോണസ് സെറ്റ് തുടങ്ങാം');
  String get revisionMode => _('Revision weeks: mostly reviews, only key new cards.', 'റിവിഷൻ ആഴ്ചകൾ: കൂടുതലും ആവർത്തനം, പ്രധാന പുതിയ കാർഡുകൾ മാത്രം.');
  String get cramMode => _('Cram mode: tough cards, topic summaries and key facts. Sittings of 10 with short breaks.', 'ക്രാം മോഡ്: പ്രയാസമുള്ള കാർഡുകൾ, ചുരുക്കങ്ങൾ, പ്രധാന വസ്തുതകൾ. 10 വീതം, ചെറിയ ഇടവേളകളോടെ.');
  String get sleepNow => _('Sleep well tonight — sleep locks in today\'s learning.', 'ഇന്ന് നന്നായി ഉറങ്ങൂ — ഉറക്കമാണ് പഠിച്ചത് ഉറപ്പിക്കുന്നത്.');
  String get examMorning => _('Exam day. You are ready.', 'ഇന്ന് പരീക്ഷ. നിങ്ങൾ തയ്യാറാണ്.');
  String get afterExam => _('How did it go?', 'പരീക്ഷ എങ്ങനെയുണ്ടായിരുന്നു?');
  String get afterExamBody => _('Set the next exam date in your profile to keep going.', 'തുടരാൻ പ്രൊഫൈലിൽ അടുത്ത പരീക്ഷാ തീയതി നൽകൂ.');
  String get nothingEnrolled => _('Pick at least one paper in your profile.', 'പ്രൊഫൈലിൽ ഒരു പേപ്പറെങ്കിലും തിരഞ്ഞെടുക്കൂ.');
  String get behindPlan => _('Today needs more time than you set. Adding a study time helps.', 'ഇന്നത്തേക്ക് നിങ്ങൾ നൽകിയതിലും കൂടുതൽ സമയം വേണം. ഒരു പഠനസമയം കൂടി ചേർക്കാം.');

  String get weeklyReport => _('Your week', 'ഈ ആഴ്ച');
  String get seeReport => _('See report', 'റിപ്പോർട്ട് കാണുക');
  String get gotIt => _('Got it', 'ശരി');
  String daysStudied(int d) => _('Studied $d of 7 days', '7-ൽ $d ദിവസം പഠിച്ചു');
  String minutesCards(int m, int c) => _('$m minutes · $c cards', '$m മിനിറ്റ് · $c കാർഡുകൾ');
  String readiness(int band) => _('Readiness: about $band%', 'തയ്യാറെടുപ്പ്: ഏകദേശം $band%');
  String get becameEasy => _('Became easy ✅', 'എളുപ്പമായി ✅');
  String get stillTough => _('Still tough ⚠️ — we\'ll push these again', 'ഇപ്പോഴും പ്രയാസം ⚠️ — ഇവ വീണ്ടും വരും');
  String slipped(int n) => _('Slipped ↩️: $n cards forgotten again', 'മറന്നുപോയവ ↩️: $n കാർഡുകൾ');
  String simpleMissed(int n) => _('Marked simple but missed later: $n', '"എളുപ്പം" എന്ന് മാർക്ക് ചെയ്ത് പിന്നീട് തെറ്റിയത്: $n');
  String teachBack(String topic) => _('Try explaining "$topic" to someone — explaining is strong revision.', '"$topic" മറ്റൊരാൾക്ക് വിശദീകരിച്ചു നോക്കൂ — അതാണ് മികച്ച റിവിഷൻ.');
  String get noneYet => _('None yet', 'ഇതുവരെ ഇല്ല');

  String get profile => _('Profile', 'പ്രൊഫൈൽ');
  String get examDate => _('Exam date', 'പരീക്ഷാ തീയതി');
  String get studyPlan => _('Study plan', 'പഠന പദ്ധതി');
  String planDays(int d) => _('$d days', '$d ദിവസം');
  String get tillExam => _('Till exam', 'പരീക്ഷ വരെ');
  String planFinish(String day, int perDay) => _(
      'All new cards done by $day · about $perDay new cards a day',
      'എല്ലാ പുതിയ കാർഡുകളും $day-നകം · ദിവസം ഏകദേശം $perDay പുതിയ കാർഡുകൾ');
  String get planDone => _('All new cards seen. Revision continues till the exam.',
      'എല്ലാ പുതിയ കാർഡുകളും കണ്ടു. പരീക്ഷ വരെ റിവിഷൻ തുടരും.');
  String get planHint => _('More papers means more cards a day, not more days. Pick a longer plan if a day feels too heavy.',
      'കൂടുതൽ പേപ്പറുകൾ എന്നാൽ ദിവസം കൂടുതൽ കാർഡുകൾ. ഒരു ദിവസം ഭാരമായി തോന്നിയാൽ നീണ്ട പദ്ധതി തിരഞ്ഞെടുക്കുക.');
  String planDaysLeft(int d) => _('$d days left in your plan', 'പദ്ധതിയിൽ $d ദിവസം ബാക്കി');
  String get estimated => _('estimated', 'ഏകദേശം');
  String get official => _('official', 'ഔദ്യോഗികം');
  String get studyTimes => _('Study times', 'പഠന സമയങ്ങൾ');
  String get minutesPerDay => _('Minutes a day', 'ദിവസം മിനിറ്റ്');
  String get papers => _('Papers', 'പേപ്പറുകൾ');
  String get quietHours => _('Quiet hours', 'നിശ്ശബ്ദ സമയം');
  String get language => _('Language', 'ഭാഷ');
  String get privacy => _('Privacy policy', 'സ്വകാര്യതാ നയം');
  String get terms => _('Terms', 'നിബന്ധനകൾ');
  String get deleteData => _('Delete my data', 'എന്റെ ഡാറ്റ ഇല്ലാതാക്കുക');
  String get deleteConfirm => _('This removes all your progress on this device and in your account. It cannot be undone.', 'ഈ ഉപകരണത്തിലെയും അക്കൗണ്ടിലെയും എല്ലാ പുരോഗതിയും നീക്കം ചെയ്യും. ഇത് തിരിച്ചെടുക്കാനാവില്ല.');
  String get cancel => _('Cancel', 'വേണ്ട');
  String get delete => _('Delete', 'ഇല്ലാതാക്കുക');
  String get signIn => _('Sign in with Google', 'Google ഉപയോഗിച്ച് സൈൻ ഇൻ');
  String get signOut => _('Sign out', 'സൈൻ ഔട്ട്');
  String get signedInAs => _('Signed in as', 'സൈൻ ഇൻ ചെയ്തത്');
  String get notSignedIn => _('Not signed in. Progress stays on this device.', 'സൈൻ ഇൻ ചെയ്തിട്ടില്ല. പുരോഗതി ഈ ഉപകരണത്തിൽ മാത്രം.');
  String get add => _('Add', 'ചേർക്കുക');
  String get save => _('Save', 'സേവ്');
  String get invite => _('Invite', 'ക്ഷണിക്കുക');
  String get inviteTitle => _('Invite friends & get rewards', 'സുഹൃത്തുക്കളെ ക്ഷണിക്കൂ, റിവാർഡുകൾ നേടൂ');

  // Onboarding
  String get chooseLanguage => _('Choose your language', 'ഭാഷ തിരഞ്ഞെടുക്കൂ');
  String get next1 => _('Next', 'അടുത്തത്');
  String get back => _('Back', 'പിന്നോട്ട്');
  String get skip => _('Skip for now', 'ഇപ്പോൾ വേണ്ട');
  String get signInWhy => _('Sign in to keep your progress safe and use it on phone and web.', 'പുരോഗതി സുരക്ഷിതമാക്കാനും ഫോണിലും വെബിലും ഉപയോഗിക്കാനും സൈൻ ഇൻ ചെയ്യൂ.');
  String get whenExam => _('When is your exam?', 'പരീക്ഷ എപ്പോഴാണ്?');
  String examSource(String s) => _('Source: $s', 'ഉറവിടം: $s');
  String get change => _('Change', 'മാറ്റുക');
  String get whichPapers => _('Which papers are you preparing for?', 'ഏതെല്ലാം പേപ്പറുകൾക്കാണ് തയ്യാറെടുക്കുന്നത്?');
  String get whenStudy => _('When can you study?', 'എപ്പോഴാണ് പഠിക്കാൻ കഴിയുക?');
  String get whenStudyHint => _('We will remind you at these times. Each sitting is about 6 minutes.', 'ഈ സമയങ്ങളിൽ ഓർമ്മിപ്പിക്കും. ഓരോ സെറ്റും ഏകദേശം 6 മിനിറ്റ്.');
  String get allowAlerts => _('Allow study alerts', 'പഠന അറിയിപ്പുകൾ അനുവദിക്കുക');
  String get allowAlertsHint => _('A heads-up at each study time and one key fact at noon. Nothing at night.', 'ഓരോ പഠനസമയത്തും ഒരു അറിയിപ്പ്, ഉച്ചയ്ക്ക് ഒരു പ്രധാന വസ്തുത. രാത്രി ഒന്നുമില്ല.');
  String get batteryHint => _('On Xiaomi, Vivo, Oppo and similar phones, set battery to "No restrictions" for this app so alerts arrive on time.', 'Xiaomi, Vivo, Oppo പോലുള്ള ഫോണുകളിൽ അറിയിപ്പുകൾ സമയത്ത് കിട്ടാൻ ഈ ആപ്പിന് ബാറ്ററി "No restrictions" ആക്കുക.');
  String get letsGo => _("Let's start", 'തുടങ്ങാം');
  String get howItWorks => _('The app plans every day for you: a few cards at a time, at your study times. Every paper you pick is covered in 100 days, then revision runs till the exam. You can stretch the plan later in Profile.', 'ഓരോ ദിവസത്തെയും പഠനം ആപ്പ് തീരുമാനിക്കും: പഠനസമയങ്ങളിൽ കുറച്ച് കാർഡുകൾ വീതം. തിരഞ്ഞെടുക്കുന്ന ഓരോ പേപ്പറും 100 ദിവസത്തിൽ പൂർത്തിയാകും, പിന്നെ പരീക്ഷ വരെ റിവിഷൻ. പിന്നീട് പ്രൊഫൈലിൽ പദ്ധതി നീട്ടാം.');

  // Plans
  String planName(PlanTier p) => switch (p) {
        PlanTier.free => _('Free cards', 'സൗജന്യ കാർഡുകൾ'),
        PlanTier.basic => _('Basic', 'ബേസിക്'),
        PlanTier.standard => _('Standard', 'സ്റ്റാൻഡേർഡ്'),
        PlanTier.premium => _('Premium', 'പ്രീമിയം'),
      };
  String featureName(PlanFeature f) => switch (f) {
        PlanFeature.allCards => _('Every daily study card of every paper', 'എല്ലാ പേപ്പറുകളിലെയും എല്ലാ ദിവസ പഠന കാർഡുകളും'),
        PlanFeature.dayQuiz => _('Day quiz on what you studied', 'അന്ന് പഠിച്ചതിൽ ഒരു ചെറു ക്വിസ്'),
        PlanFeature.modelTests => _('Full model tests for every paper', 'എല്ലാ പേപ്പറുകൾക്കും മുഴുവൻ മോഡൽ ടെസ്റ്റുകൾ'),
        PlanFeature.revision => _('Revision weeks before the exam', 'പരീക്ഷയ്ക്ക് മുമ്പ് റിവിഷൻ ആഴ്ചകൾ'),
        PlanFeature.mistakes => _('Mistakes list to fix what you got wrong', 'തെറ്റിയവ ശരിയാക്കാൻ തെറ്റുകളുടെ ലിസ്റ്റ്'),
        PlanFeature.aiHelp => _('AI doubt help on any card', 'ഏതു കാർഡിലും AI സംശയനിവാരണം'),
        PlanFeature.cram => _('2-day cram mode before the exam', 'പരീക്ഷയ്ക്ക് മുമ്പുള്ള 2 ദിവസം ക്രാം മോഡ്'),
        PlanFeature.stepByStep => _('Step-by-step numerical solutions', 'ന്യൂമറിക്കലുകൾ ഘട്ടം ഘട്ടമായി'),
        PlanFeature.pastPapers => _('Past papers with answers', 'മുൻ ചോദ്യപേപ്പറുകൾ ഉത്തരങ്ങളോടെ'),
        PlanFeature.reports => _('Weekly progress reports', 'ആഴ്ചതോറും പുരോഗതി റിപ്പോർട്ട്'),
      };
  String get plansTitle => _('Choose your plan', 'നിങ്ങളുടെ പ്ലാൻ തിരഞ്ഞെടുക്കൂ');
  String get plansNote => _('Paid monthly. Cancel any time in Google Play.', 'മാസംതോറും പണമടയ്ക്കാം. എപ്പോൾ വേണമെങ്കിലും Google Play-ൽ റദ്ദാക്കാം.');
  String perMonth(String price) => _('$price/month', 'മാസം $price');
  String firstMonth(String price) => _('$price first month', 'ആദ്യ മാസം $price');
  String thenMonthly(String price) => _('Then $price every month.', 'പിന്നീട് എല്ലാ മാസവും $price.');
  String planRenews(String day) => _('Renews on $day', '$day-ന് പുതുക്കും');
  String planEnds(String day) => _('Cancelled. Open until $day', 'റദ്ദാക്കി. $day വരെ ഉപയോഗിക്കാം');
  String get managePlan => _('Change or cancel in Google Play', 'Google Play-ൽ മാറ്റുകയോ റദ്ദാക്കുകയോ ചെയ്യാം');
  String get yourPlan => _('Your plan', 'നിങ്ങളുടെ പ്ലാൻ');
  String get bestValue => _('Best value', 'ഏറ്റവും ലാഭം');
  String get planCurrent => _('Current plan', 'ഇപ്പോഴത്തെ പ്ലാൻ');
  String planIncludes(PlanTier below) => _('Everything in ${planName(below)}, plus:', '${planName(below)}-ലുള്ളതെല്ലാം, കൂടാതെ:');
  String onlyMore(String amount, PlanTier than) => _('Only $amount a month more than ${planName(than)}', '${planName(than)}-നേക്കാൾ മാസം $amount മാത്രം കൂടുതൽ');
  String getPlan(PlanTier p, String price) => _('Get ${planName(p)} · $price', '${planName(p)} എടുക്കാം · $price');
  String upgradeTo(PlanTier p, String price) => _('Upgrade to ${planName(p)} · $price', '${planName(p)}-ലേക്ക് മാറാം · $price');
  String get upgradeNote => _('When you upgrade, you pay the difference for the days left this month. Then the new price every month.', 'മാറുമ്പോൾ ഈ മാസം ബാക്കിയുള്ള ദിവസങ്ങൾക്ക് വ്യത്യാസമുള്ള തുക മാത്രം. പിന്നീട് എല്ലാ മാസവും പുതിയ വില.');
  String get seePlans => _('See plans', 'പ്ലാനുകൾ കാണുക');
  String seePlansFrom(String price) => _('See plans · from $price', 'പ്ലാനുകൾ കാണുക · $price മുതൽ');
  String inPlan(PlanTier p) => _('In ${planName(p)}', '${planName(p)}-ൽ');
  String lockedFeature(PlanFeature f) => _('${featureName(f)} — in ${planName(f.tier)}', '${featureName(f)} — ${planName(f.tier)}-ൽ');
  String get freeCardsPlan => _('Try the first cards of each paper', 'ഓരോ പേപ്പറിലെയും ആദ്യ കാർഡുകൾ സൗജന്യം');
  String freeCards(int n) => _('$n free cards a paper', 'ഓരോ പേപ്പറിലും $n സൗജന്യ കാർഡുകൾ');
  String freeLeftLine(int n) => n == 0
      ? _('Free cards done.', 'സൗജന്യ കാർഡുകൾ കഴിഞ്ഞു.')
      : _('$n free cards left.', 'ഇനി $n സൗജന്യ കാർഡുകൾ.');
  String unlockTitle(String paper) => _('Keep going with $paper', '$paper തുടർന്ന് പഠിക്കാം');
  String unlockBody(int free) => _(
      'The first $free cards of each paper are free. A monthly plan opens every card of every paper.',
      'ഓരോ പേപ്പറിലെയും ആദ്യ $free കാർഡുകൾ സൗജന്യമാണ്. ഒരു മാസ പ്ലാൻ എടുത്താൽ എല്ലാ പേപ്പറുകളിലെയും എല്ലാ കാർഡുകളും തുറക്കും.');
  String get couponCode => _('Coupon code', 'കൂപ്പൺ കോഡ്');
  String get apply => _('Apply', 'ഉപയോഗിക്കുക');
  String couponOff(int pct, String code) => _('$code: $pct% off', '$code: $pct% കിഴിവ്');
  String get removeCoupon => _('Remove', 'മാറ്റുക');
  String get couponDone => _('Coupon accepted. Your plan is open.', 'കൂപ്പൺ സ്വീകരിച്ചു. നിങ്ങളുടെ പ്ലാൻ തുറന്നു.');
  String get signInToUnlock => _('Sign in first, so your plan stays with your account on phone and web.', 'ആദ്യം സൈൻ ഇൻ ചെയ്യൂ, പ്ലാൻ ഫോണിലും വെബിലും നിങ്ങളുടെ അക്കൗണ്ടിൽ ഉണ്ടാകും.');
  String get buyOnAndroid => _('Buying works in the Android app through Google Play. A plan you buy there opens here too.', 'Google Play വഴി Android ആപ്പിലാണ് വാങ്ങേണ്ടത്. അവിടെ വാങ്ങുന്ന പ്ലാൻ ഇവിടെയും തുറക്കും.');
  String get checkoutNote => _('Paid through Google Play. Your plan renews every month at the price shown until you cancel in Google Play. After you cancel, it stays open till the end of the month you paid for.', 'Google Play വഴി പണമടയ്ക്കാം. Google Play-ൽ റദ്ദാക്കുന്നതുവരെ കാണിച്ച വിലയിൽ എല്ലാ മാസവും പ്ലാൻ പുതുക്കും. റദ്ദാക്കിയാലും പണമടച്ച മാസം തീരുംവരെ ഉപയോഗിക്കാം.');

  // Practice (offered after today's quota)
  String get dayQuizTitle => _('Day quiz', 'ഇന്നത്തെ ക്വിസ്');
  String dayQuizBody(int n) => _('$n quick questions on what you studied today.', 'ഇന്ന് പഠിച്ചതിൽ നിന്ന് $n ചോദ്യങ്ങൾ.');
  String get startQuiz => _('Start quiz', 'ക്വിസ് തുടങ്ങാം');
  String modelTestTitle(String paper) => _('Model test · $paper', 'മോഡൽ ടെസ്റ്റ് · $paper');
  String modelTestBody(int n, int min) => _('$n objective questions in $min minutes, like the exam. Answers at the end.', '$min മിനിറ്റിൽ $n ചോദ്യങ്ങൾ, പരീക്ഷ പോലെ. ഉത്തരങ്ങൾ അവസാനം.');
  String get startTest => _('Start test', 'ടെസ്റ്റ് തുടങ്ങാം');
  String lastTest(int score, int total) => _('Last model test: $score/$total', 'കഴിഞ്ഞ മോഡൽ ടെസ്റ്റ്: $score/$total');
  String mistakesTitle(int n) => _('$n mistakes to fix', 'ശരിയാക്കാൻ $n തെറ്റുകൾ');
  String get mistakesBody => _('Cards you got wrong come back here until you rate them Understood.', 'തെറ്റിയ കാർഡുകൾ "മനസ്സിലായി" എന്ന് രേഖപ്പെടുത്തുന്നതുവരെ ഇവിടെ വരും.');
  String get fixMistakes => _('Fix mistakes', 'തെറ്റുകൾ ശരിയാക്കാം');
  String pastPaperTitle(int year, String paper) => _('Past paper · $year $paper', 'മുൻ ചോദ്യപേപ്പർ · $year $paper');
  String pastPaperBody(int from, int to, int total) => _('Questions $from–$to of $total, with answers.', '$total-ൽ $from–$to ചോദ്യങ്ങൾ, ഉത്തരങ്ങളോടെ.');
  String get startPastPaper => _('Start', 'തുടങ്ങാം');
  String questionOf(int i, int n) => _('Question $i of $n', 'ചോദ്യം $i / $n');
  String get submit => _('Submit test', 'ടെസ്റ്റ് സമർപ്പിക്കാം');
  String get nextQuestion => _('Next', 'അടുത്തത്');
  String get correct => _('Correct', 'ശരി');
  String get wrong => _('Not this one', 'ഇതല്ല');
  String scoreLine(int s, int n) => _('You scored $s out of $n', '$n-ൽ $s മാർക്ക്');
  String get wrongGoToMistakes => _('Wrong answers are on your mistakes list.', 'തെറ്റിയവ തെറ്റുകളുടെ ലിസ്റ്റിൽ ചേർത്തു.');
  String get reviewAnswers => _('Your answers', 'നിങ്ങളുടെ ഉത്തരങ്ങൾ');
  String get done => _('Done', 'കഴിഞ്ഞു');
  String timeLeft(String t) => _('$t left', '$t ബാക്കി');
  String get timeUp => _('Time is up. Your answers are submitted.', 'സമയം കഴിഞ്ഞു. ഉത്തരങ്ങൾ സമർപ്പിച്ചു.');
  String get leaveTest => _('Leave the test? Answers so far are marked.', 'ടെസ്റ്റ് നിർത്തണോ? ഇതുവരെയുള്ള ഉത്തരങ്ങൾ മാർക്ക് ചെയ്യും.');
  String get leave => _('Leave', 'നിർത്താം');
  String get stay => _('Keep going', 'തുടരാം');
  String askedIn(String src) => _('Asked in: $src', 'ചോദിച്ചത്: $src');
  String get gotItRight => _('I got it', 'എനിക്ക് ശരിയായി');
  String get missedIt => _('I missed it', 'എനിക്ക് തെറ്റി');

  // AI doubt help
  String get askDoubt => _('Ask a doubt', 'സംശയം ചോദിക്കാം');
  String get doubtHint => _('What is not clear about this card?', 'ഈ കാർഡിൽ എന്താണ് മനസ്സിലാകാത്തത്?');
  String get ask => _('Ask', 'ചോദിക്കാം');
  String get aiNote => _('Answered by AI from this card. Check your guide book if in doubt.', 'ഈ കാർഡ് അടിസ്ഥാനമാക്കി AI നൽകിയ ഉത്തരം. സംശയമുണ്ടെങ്കിൽ ഗൈഡ് ബുക്ക് നോക്കുക.');
  String get report => _('Report', 'റിപ്പോർട്ട്');
  String get reported => _('Thanks. We will check this answer.', 'നന്ദി. ഈ ഉത്തരം ഞങ്ങൾ പരിശോധിക്കും.');
  String get aiOffline => _('AI help needs the internet. Try again when you are online.', 'AI സഹായത്തിന് ഇന്റർനെറ്റ് വേണം. ഓൺലൈനായ ശേഷം വീണ്ടും ശ്രമിക്കൂ.');

  // Locked on lower plans
  String get stepsLocked => _('Premium shows every step of this numerical with the reason for each.', 'ഈ ന്യൂമറിക്കലിന്റെ ഓരോ ഘട്ടവും കാരണം സഹിതം പ്രീമിയത്തിൽ കാണാം.');
  String get reportLocked => _('Your weekly progress report is ready in Premium.', 'നിങ്ങളുടെ ആഴ്ചതോറുമുള്ള പുരോഗതി റിപ്പോർട്ട് പ്രീമിയത്തിൽ തയ്യാർ.');
  String upsellTitle(PlanTier p) => _('More with ${planName(p)}', '${planName(p)}-ൽ കൂടുതൽ');
  String get working => _('Working…', 'ശ്രമിക്കുന്നു…');
}

class TScope extends InheritedWidget {
  const TScope({super.key, required this.t, required super.child});
  final T t;

  static T? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TScope>()?.t;

  @override
  bool updateShouldNotify(TScope old) => old.t.lang != t.lang;
}
