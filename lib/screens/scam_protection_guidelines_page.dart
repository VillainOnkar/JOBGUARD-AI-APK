import 'dart:math';

import 'package:flutter/material.dart';
import '../services/quiz_ai_service.dart';

enum GuidelineLanguage {
  en('English', 'EN'),
  hi('हिन्दी', 'HI'),
  mr('मराठी', 'MR'),
  kn('ಕನ್ನಡ', 'KN');

  final String nativeLabel;
  final String shortCode;
  const GuidelineLanguage(this.nativeLabel, this.shortCode);
}

class _GuidelineCardItem {
  final String title;
  final String description;
  final IconData icon;
  final Color color;

  const _GuidelineCardItem({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
  });
}

class _ComparisonPair {
  final String redFlagExample;
  final String safeExample;

  const _ComparisonPair({
    required this.redFlagExample,
    required this.safeExample,
  });
}

class _GuidelineTranslations {
  final String pageTitle;
  final String pageSubtitle;
  final String languageLabel;
  final String appGuideHeading;
  final String appGuideSubtitle;
  final String redFlagsHeading;
  final String comparisonHeading;
  final String fakeColLabel;
  final String genuineColLabel;
  final String safetyStepsHeading;
  final String emergencyNoteTitle;
  final String emergencyNoteBody;
  final String scanCtaLabel;
  final List<_GuidelineCardItem> appUsageSteps;
  final List<_GuidelineCardItem> redFlags;
  final List<_ComparisonPair> comparisons;
  final List<String> safetySteps;

  const _GuidelineTranslations({
    required this.pageTitle,
    required this.pageSubtitle,
    required this.languageLabel,
    required this.appGuideHeading,
    required this.appGuideSubtitle,
    required this.redFlagsHeading,
    required this.comparisonHeading,
    required this.fakeColLabel,
    required this.genuineColLabel,
    required this.safetyStepsHeading,
    required this.emergencyNoteTitle,
    required this.emergencyNoteBody,
    required this.scanCtaLabel,
    required this.appUsageSteps,
    required this.redFlags,
    required this.comparisons,
    required this.safetySteps,
  });
}

class ScamProtectionGuidelinesPage extends StatefulWidget {
  final VoidCallback? onOpenScanner;
  final GuidelineLanguage initialLanguage;

  const ScamProtectionGuidelinesPage({
    super.key,
    this.onOpenScanner,
    this.initialLanguage = GuidelineLanguage.en,
  });

  @override
  State<ScamProtectionGuidelinesPage> createState() =>
      _ScamProtectionGuidelinesPageState();
}

class _ScamProtectionGuidelinesPageState
    extends State<ScamProtectionGuidelinesPage>
    with TickerProviderStateMixin {
  late GuidelineLanguage _selectedLanguage;
  int _activeGuideStep = 0;
  late final AnimationController _pulseController;
  final Set<int> _checkedSafetyItems = <int>{};
  int _quizIndex = 0;
  int _quizScore = 0;
  int? _selectedQuizAnswer;
  bool _quizFinished = false;
  bool _quizLoading = true;
  String? _quizError;
  List<Map<String, dynamic>> _quizQuestions = [];

  static const List<Map<String, Object>> _legacyQuizQuestions = [
    {
      'question': 'A recruiter asks for ₹1,499 as an interview confirmation fee. What should you do?',
      'answers': ['Pay quickly to secure the interview', 'Do not pay; verify the vacancy through official company channels', 'Share your UPI PIN first'],
      'correct': 1,
      'why': 'A demand for money to get an interview is a major warning sign. Pause and verify independently.'
    },
    {
      'question': 'You receive an offer from a free email address claiming to represent a famous company.',
      'answers': ['Trust the company logo', 'Reply with Aadhaar and bank details', 'Verify the sender domain and vacancy on the official careers site'],
      'correct': 2,
      'why': 'Logos can be copied. Verify the sender and job listing using contact details found independently.'
    },
    {
      'question': 'Someone asks for your OTP to release your internship offer.',
      'answers': ['Never share the OTP', 'Share it if they sound professional', 'Send it after the offer letter'],
      'correct': 0,
      'why': 'Never disclose OTPs, UPI PINs, passwords or remote-access codes to a recruiter.'
    },
  ];

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _selectedLanguage = widget.initialLanguage;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat(reverse: true);
    _loadNewQuiz();
  }

  Future<void> _loadNewQuiz() async {
    if (!mounted) return;
    setState(() {
      _quizLoading = true;
      _quizError = null;
      _quizFinished = false;
      _quizIndex = 0;
      _quizScore = 0;
      _selectedQuizAnswer = null;
    });

    try {
      final language = switch (_selectedLanguage) {
        GuidelineLanguage.hi => 'Hindi',
        GuidelineLanguage.mr => 'Marathi',
        GuidelineLanguage.kn => 'Kannada',
        GuidelineLanguage.en => 'English',
      };
      final generated = await QuizAiService.generateQuiz(
        difficulty: 'Medium',
        language: language,
      );
      if (!mounted) return;
      // Shuffle answer positions independently for every question. The correct
      // answer is stored as text, so its identity remains correct after shuffling.
      final shuffledQuestions = generated.map((question) {
        final options = List<String>.from(question['options'] as List<String>);
        options.shuffle(Random());
        return <String, dynamic>{...question, 'options': options};
      }).toList();
      setState(() {
        _quizQuestions = shuffledQuestions;
        _quizLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _quizLoading = false;
        _quizError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  static final Map<GuidelineLanguage, _GuidelineTranslations> _contentByLang = {
    GuidelineLanguage.en: const _GuidelineTranslations(
      pageTitle: 'Scam Protection Guidelines',
      pageSubtitle: 'Simple rules + how to use JobGuard AI to stay safe',
      languageLabel: 'Read in your preferred language',
      appGuideHeading: 'How to Use JobGuard AI Step-by-Step',
      appGuideSubtitle: 'Tap any step below to see how this app protects you',
      redFlagsHeading: 'Warning Signs You Should Never Ignore',
      comparisonHeading: 'Scam Offer vs. Genuine Offer',
      fakeColLabel: 'Scam Pattern',
      genuineColLabel: 'Genuine Pattern',
      safetyStepsHeading: 'Practical Steps Before You Apply or Pay',
      emergencyNoteTitle: 'Already Paid Money or Shared Bank/OTP Details?',
      emergencyNoteBody:
          'Stop chatting immediately, block the sender, save screenshots and payment references, and report through official cybercrime / bank channels right away.',
      scanCtaLabel: 'Open AI Scanner Now',
      appUsageSteps: [
        _GuidelineCardItem(
          title: '1. Pick Any Scan Mode (URL, QR, Screenshot, PDF, Text)',
          description:
              'Got a job link, WhatsApp message, offer PDF, or QR code? Open Scans, choose the matching tab, and paste or upload it before trusting.',
          icon: Icons.radar_rounded,
          color: Color(0xFF0D9488),
        ),
        _GuidelineCardItem(
          title: '2. Read Risk Score, Warning Signs & Evidence',
          description:
              'The AI report highlights suspicious promises, payment demands, or risky links in plain words and gives a clear next action.',
          icon: Icons.fact_check_rounded,
          color: Color(0xFF2563EB),
        ),
        _GuidelineCardItem(
          title: '3. Ask Follow-Up Questions & Export PDF',
          description:
              'Unsure about a clause or recruiter claim? Ask follow-up questions in the chat box, save the report, or share a PDF copy.',
          icon: Icons.forum_outlined,
          color: Color(0xFF7C3AED),
        ),
        _GuidelineCardItem(
          title: '4. Track History in Scan Activity',
          description:
              'Every saved scan stays in Scan Activity. Filter by High Risk, Moderate Risk, or Safe anytime to review past offers.',
          icon: Icons.history_rounded,
          color: Color(0xFFD97706),
        ),
      ],
      redFlags: [
        _GuidelineCardItem(
          title: 'Registration, Training, Kit, or Deposit Fees',
          description:
              'Legitimate employers do not charge money for job interviews, offer letters, ID cards, uniforms, or laptops.',
          icon: Icons.payments_outlined,
          color: Color(0xFFEF4444),
        ),
        _GuidelineCardItem(
          title: 'Telegram / WhatsApp-Only Interviews',
          description:
              'Be very careful if someone offers instant selection after a quick chat without proper interviews or official emails.',
          icon: Icons.chat_bubble_outline_rounded,
          color: Color(0xFFF97316),
        ),
        _GuidelineCardItem(
          title: 'Fake Domains & Free Email IDs',
          description:
              'Watch out for free email accounts or misspelled company names pretending to be well-known brands.',
          icon: Icons.alternate_email_rounded,
          color: Color(0xFFEAB308),
        ),
        _GuidelineCardItem(
          title: 'High Salary for Zero Effort + Urgency',
          description:
              'Unrealistically high pay for simple tasks with a "pay in 30 minutes or lose the offer" threat is a classic trap.',
          icon: Icons.timer_outlined,
          color: Color(0xFFEC4899),
        ),
      ],
      comparisons: [
        _ComparisonPair(
          redFlagExample: 'Pay ₹999 onboarding fee via UPI to get your offer letter today.',
          safeExample: 'No fee at any stage; offer letter and terms are shared officially.',
        ),
        _ComparisonPair(
          redFlagExample: 'HR contacts you on Telegram from a random handle with no company site.',
          safeExample: 'Recruiter uses official company email and role is listed on careers portal.',
        ),
        _ComparisonPair(
          redFlagExample: 'Asked to share OTP, UPI PIN, or remote screen access to verify account.',
          safeExample: 'Bank/salary details are added only after genuine onboarding on official HR systems.',
        ),
      ],
      safetySteps: [
        'Check the job role directly on the company’s official careers page.',
        'Verify the recruiter’s profile and company history on LinkedIn.',
        'Scan every suspicious link, message, or offer PDF in JobGuard AI first.',
        'Never share OTPs, bank PINs, card numbers, or screen-sharing access.',
      ],
    ),
    GuidelineLanguage.hi: const _GuidelineTranslations(
      pageTitle: 'स्कैम सुरक्षा गाइडलाइंस',
      pageSubtitle: 'आसान नियम + JobGuard AI से सुरक्षित रहने का पूरा तरीका',
      languageLabel: 'अपनी पसंद की भाषा चुनें',
      appGuideHeading: 'JobGuard AI का इस्तेमाल कैसे करें (Step-by-Step)',
      appGuideSubtitle: 'हर स्टेप समझने के लिए नीचे किसी भी कार्ड पर टैप करें',
      redFlagsHeading: 'ख़तरे के वे संकेत जिन्हें कभी नज़रअंदाज़ न करें',
      comparisonHeading: 'फ़र्ज़ी ऑफ़र बनाम असली ऑफ़र',
      fakeColLabel: 'स्कैम का तरीका',
      genuineColLabel: 'असली पहचान',
      safetyStepsHeading: 'अप्लाई या किसी भी कदम से पहले ज़रूरी बातें',
      emergencyNoteTitle: 'क्या आपने पहले ही पैसे भेज दिए या बैंक/OTP जानकारी दे दी?',
      emergencyNoteBody:
          'तुरंत चैट बंद करें, भेजने वाले को ब्लॉक करें, स्क्रीनशॉट और पेमेंट रेफ़रेंस सुरक्षित रखें, और आधिकारिक साइबर हेल्पलाइन / बैंक को तुरंत सूचित करें।',
      scanCtaLabel: 'AI स्कैनर अभी खोलें',
      appUsageSteps: [
        _GuidelineCardItem(
          title: '1. सही स्कैन मोड चुनें (URL, QR, Screenshot, PDF, Text)',
          description:
              'कोई जॉब लिंक, WhatsApp मैसेज, ऑफ़र PDF या QR कोड मिला है? Scans में जाकर सही टैब चुनें और भरोसा करने से पहले स्कैन करें।',
          icon: Icons.radar_rounded,
          color: Color(0xFF0D9488),
        ),
        _GuidelineCardItem(
          title: '2. Risk Score, Warning Signs और Evidence देखें',
          description:
              'AI रिपोर्ट आसान भाषा में बताती है कि मैसेज या लिंक में क्या संदिग्ध है, जोखिम कितना है, और आगे क्या करना चाहिए।',
          icon: Icons.fact_check_rounded,
          color: Color(0xFF2563EB),
        ),
        _GuidelineCardItem(
          title: '3. Follow-up सवाल पूछें और PDF शेयर करें',
          description:
              'किसी शर्त या ऑफर पर शक हो तो नीचे चैट बॉक्स में सवाल पूछें, रिपोर्ट सेव करें, या PDF रिपोर्ट शेयर करें।',
          icon: Icons.forum_outlined,
          color: Color(0xFF7C3AED),
        ),
        _GuidelineCardItem(
          title: '4. Scan Activity में पुराना रिकॉर्ड देखें',
          description:
              'सेव किए गए सभी स्कैन Scan Activity में रहते हैं। आप High Risk, Moderate Risk या Safe फ़िल्टर से आसानी से देख सकते हैं।',
          icon: Icons.history_rounded,
          color: Color(0xFFD97706),
        ),
      ],
      redFlags: [
        _GuidelineCardItem(
          title: 'रजिस्ट्रेशन, ट्रेनिंग, किट या सिक्योरिटी फ़ीस',
          description:
              'असली कंपनियाँ इंटरव्यू, ऑफ़र लेटर, ID कार्ड, किट या लैपटॉप के नाम पर पैसे नहीं माँगतीं।',
          icon: Icons.payments_outlined,
          color: Color(0xFFEF4444),
        ),
        _GuidelineCardItem(
          title: 'सिर्फ़ Telegram या WhatsApp पर इंटरव्यू/चयन',
          description:
              'बिना सही इंटरव्यू या आधिकारिक ईमेल के सिर्फ़ चैट पर तुरंत सिलेक्शन का दावा हो तो सावधान रहें।',
          icon: Icons.chat_bubble_outline_rounded,
          color: Color(0xFFF97316),
        ),
        _GuidelineCardItem(
          title: 'नक़ली डोमेन और फ़्री ईमेल ID',
          description:
              'बड़ी कंपनी का नाम लेकर आने वाले ईमेल में गलत स्पेलिंग या फ़्री ईमेल ID दिखें तो सतर्क हो जाएँ।',
          icon: Icons.alternate_email_rounded,
          color: Color(0xFFEAB308),
        ),
        _GuidelineCardItem(
          title: 'आसान काम पर भारी सैलरी + जल्दबाज़ी का दबाव',
          description:
              '"आधे घंटे में पेमेंट करो वरना ऑफ़र चला जाएगा" जैसी जल्दबाज़ी ज़्यादातर स्कैम में होती है।',
          icon: Icons.timer_outlined,
          color: Color(0xFFEC4899),
        ),
      ],
      comparisons: [
        _ComparisonPair(
          redFlagExample: 'ऑफ़र लेटर पाने के लिए अभी UPI से ₹999 रजिस्ट्रेशन फ़ीस भरें।',
          safeExample: 'भर्ती के किसी भी चरण में कोई फ़ीस नहीं; ऑफ़र लेटर आधिकारिक माध्यम से मिलता है।',
        ),
        _ComparisonPair(
          redFlagExample: 'अज्ञात Telegram ID से मैसेज, कंपनी की आधिकारिक वेबसाइट भी नहीं।',
          safeExample: 'आधिकारिक कंपनी ईमेल से संपर्क और करियर पेज पर वैकेंसी की पुष्टि।',
        ),
        _ComparisonPair(
          redFlagExample: 'अकाउंट वेरिफ़ाई करने के बहाने OTP, UPI PIN या स्क्रीन शेयरिंग माँगना।',
          safeExample: 'OTP या PIN कभी किसी को न दें; सैलरी विवरण केवल असली ऑनबोर्डिंग में दें।',
        ),
      ],
      safetySteps: [
        'जॉब रोल की पुष्टि कंपनी की आधिकारिक करियर वेबसाइट पर ज़रूर करें।',
        'LinkedIn पर रिक्रूटर और कंपनी की प्रोफ़ाइल जांचें।',
        'किसी भी संदिग्ध लिंक, मैसेज या PDF को पहले JobGuard AI में स्कैन करें।',
        'OTP, बैंक PIN, कार्ड नंबर या स्क्रीन शेयरिंग किसी के साथ साझा न करें।',
      ],
    ),
    GuidelineLanguage.mr: const _GuidelineTranslations(
      pageTitle: 'स्कॅम संरक्षण मार्गदर्शक तत्त्वे',
      pageSubtitle: 'सोपे नियम + JobGuard AI वापरून सुरक्षित राहण्याचा संपूर्ण मार्ग',
      languageLabel: 'तुमची आवडती भाषा निवडा',
      appGuideHeading: 'JobGuard AI कसे वापरावे (Step-by-Step)',
      appGuideSubtitle: 'प्रत्येक टप्पा समजून घेण्यासाठी खालील कार्डवर टॅप करा',
      redFlagsHeading: 'धोक्याची चिन्हे — कधीही दुर्लक्ष करू नका',
      comparisonHeading: 'बनावट ऑफर विरुद्ध खरी ऑफर',
      fakeColLabel: 'स्कॅमचा प्रकार',
      genuineColLabel: 'खरी ओळख',
      safetyStepsHeading: 'अर्ज करण्यापूर्वी किंवा निर्णय घेण्यापूर्वी सुरक्षित पावले',
      emergencyNoteTitle: 'तुम्ही आधीच पैसे पाठवलेत किंवा बँक/OTP माहिती दिली आहे का?',
      emergencyNoteBody:
          'तात्काळ चॅट थांबवा, पाठवणाऱ्याला ब्लॉक करा, स्क्रीनशॉट आणि पेमेंट तपशील जतन करा आणि अधिकृत सायबर हेल्पलाइन / बँकेशी त्वरित संपर्क साधा.',
      scanCtaLabel: 'AI स्कॅनर आता उघडा',
      appUsageSteps: [
        _GuidelineCardItem(
          title: '1. योग्य स्कॅन मोड निवडा (URL, QR, Screenshot, PDF, Text)',
          description:
              'नोकरीची लिंक, WhatsApp मेसेज, ऑफर PDF किंवा QR कोड आला असेल तर Scans मध्ये जाऊन योग्य पर्याय निवडा आणि आधी स्कॅन करा.',
          icon: Icons.radar_rounded,
          color: Color(0xFF0D9488),
        ),
        _GuidelineCardItem(
          title: '2. Risk Score, Warning Signs आणि Evidence तपासा',
          description:
              'AI रिपोर्ट सोप्या भाषेत सांगते की मेसेज किंवा लिंकमध्ये काय संशयास्पद आहे, धोका किती आहे आणि पुढे काय करावे.',
          icon: Icons.fact_check_rounded,
          color: Color(0xFF2563EB),
        ),
        _GuidelineCardItem(
          title: '3. Follow-up प्रश्न विचारा आणि PDF शेअर करा',
          description:
              'कोणत्याही अटीबद्दल शंका असल्यास चॅट बॉक्समध्ये प्रश्न विचारा, रिपोर्ट सेव्ह करा किंवा PDF रिपोर्ट शेअर करा.',
          icon: Icons.forum_outlined,
          color: Color(0xFF7C3AED),
        ),
        _GuidelineCardItem(
          title: '4. Scan Activity मध्ये जुने स्कॅन्स पहा',
          description:
              'सेव्ह केलेले सर्व स्कॅन्स Scan Activity मध्ये राहतात. High Risk, Moderate Risk किंवा Safe फिल्टर वापरून तुम्ही ते कधीही पाहू शकता.',
          icon: Icons.history_rounded,
          color: Color(0xFFD97706),
        ),
      ],
      redFlags: [
        _GuidelineCardItem(
          title: 'नोंदणी, प्रशिक्षण, किट किंवा डिपॉझिट शुल्क',
          description:
              'खऱ्या कंपन्या मुलाखत, ऑफर लेटर, ID कार्ड, किट किंवा लॅपटॉपसाठी पैशांची मागणी करत नाहीत.',
          icon: Icons.payments_outlined,
          color: Color(0xFFEF4444),
        ),
        _GuidelineCardItem(
          title: 'फक्त Telegram किंवा WhatsApp वर मुलाखत/निवड',
          description:
              'योग्य मुलाखत किंवा अधिकृत ईमेलशिवाय केवळ चॅटवर लगेच निवड होत असेल तर सावध राहा.',
          icon: Icons.chat_bubble_outline_rounded,
          color: Color(0xFFF97316),
        ),
        _GuidelineCardItem(
          title: 'बनावट डोमेन्स आणि मोफत ईमेल ID',
          description:
              'मोठ्या कंपनीच्या नावाने आलेल्या ईमेलमध्ये चुकीचे स्पेलिंग किंवा मोफत ईमेल पत्ता असल्यास लक्ष द्या.',
          icon: Icons.alternate_email_rounded,
          color: Color(0xFFEAB308),
        ),
        _GuidelineCardItem(
          title: 'सोप्या कामावर मोठा पगार + घाईचा दबाव',
          description:
              '"काही मिनिटांत पैसे भरा नाहीतर ऑफर जाईल" अशी घाई करून फसवणूक केली जाते.',
          icon: Icons.timer_outlined,
          color: Color(0xFFEC4899),
        ),
      ],
      comparisons: [
        _ComparisonPair(
          redFlagExample: 'ऑफर लेटरसाठी आताच UPI वर ₹999 शुल्क भरा.',
          safeExample: 'भरती प्रक्रियेत कोणतेही शुल्क नाही; ऑफर लेटर अधिकृतपणे दिले जाते.',
        ),
        _ComparisonPair(
          redFlagExample: 'अज्ञात Telegram वरून संपर्क, कंपनीची अधिकृत माहिती नाही.',
          safeExample: 'अधिकृत कंपनी ईमेलवरून संपर्क आणि करिअर पेजवर नोकरीची खात्री.',
        ),
        _ComparisonPair(
          redFlagExample: 'खाते तपासण्याच्या नावाखाली OTP, UPI PIN किंवा स्क्रीन शेअरिंग मागणे.',
          safeExample: 'OTP किंवा PIN कोणालाही देऊ नका; तपशील फक्त अधिकृत ऑनबोर्डिंगमध्ये द्या.',
        ),
      ],
      safetySteps: [
        'नोकरीची जाहिरात कंपनीच्या अधिकृत करिअर वेबसाइटवर तपासा.',
        'LinkedIn वर रिक्रूटर आणि कंपनीची माहिती पडताळा.',
        'संशयास्पद लिंक, मेसेज किंवा PDF आधी JobGuard AI मध्ये स्कॅन करा.',
        'OTP, बँक PIN, कार्ड तपशील किंवा स्क्रीन शेअरिंग कोणालाही देऊ नका.',
      ],
    ),
    GuidelineLanguage.kn: const _GuidelineTranslations(
      pageTitle: 'ವಂಚನೆ ರಕ್ಷಣಾ ಮಾರ್ಗಸೂಚಿಗಳು',
      pageSubtitle: 'ಸರಳ ನಿಯಮಗಳು + JobGuard AI ಬಳಸಿ ಸುರಕ್ಷಿತವಾಗಿರುವ ವಿಧಾನ',
      languageLabel: 'ನಿಮ್ಮ ನೆಚ್ಚಿನ ಭಾಷೆಯನ್ನು ಆಯ್ಕೆಮಾಡಿ',
      appGuideHeading: 'JobGuard AI ಅನ್ನು ಹೇಗೆ ಬಳಸುವುದು (Step-by-Step)',
      appGuideSubtitle: 'ಪ್ರತಿ ಹಂತವನ್ನು ತಿಳಿಯಲು ಕೆಳಗಿನ ಕಾರ್ಡ್‌ಗಳನ್ನು ಟ್ಯಾಪ್ ಮಾಡಿ',
      redFlagsHeading: 'ಎಂದಿಗೂ ನಿರ್ಲಕ್ಷಿಸಬಾರದ ಅಪಾಯದ ಸೂಚನೆಗಳು',
      comparisonHeading: 'ನಕಲಿ ಆಫರ್ vs ನಿಜವಾದ ಆಫರ್',
      fakeColLabel: 'ವಂಚನೆ ಮಾದರಿ',
      genuineColLabel: 'ನಿಜವಾದ ಮಾದರಿ',
      safetyStepsHeading: 'ಅರ್ಜಿ ಸಲ್ಲಿಸುವ ಮೊದಲು ಪಾಲಿಸಬೇಕಾದ ಸುರಕ್ಷಿತ ಕ್ರಮಗಳು',
      emergencyNoteTitle: 'ಈಗಾಗಲೇ ಹಣ ಪಾವತಿಸಿದ್ದೀರಾ ಅಥವಾ ಬ್ಯಾಂಕ್/OTP ವಿವರ ನೀಡಿದ್ದೀರಾ?',
      emergencyNoteBody:
          'ತಕ್ಷಣ ಚಾಟ್ ನಿಲ್ಲಿಸಿ, ಕಳುಹಿಸಿದವರನ್ನು ಬ್ಲಾಕ್ ಮಾಡಿ, ಸ್ಕ್ರೀನ್‌ಶಾಟ್ ಮತ್ತು ಪಾವತಿ ವಿವರಗಳನ್ನು ಉಳಿಸಿ, ಅಧಿಕೃತ ಸೈಬರ್ ಸಹಾಯವಾಣಿ / ಬ್ಯಾಂಕ್ ಅನ್ನು ತಕ್ಷಣ ಸಂಪರ್ಕಿಸಿ.',
      scanCtaLabel: 'AI ಸ್ಕ್ಯಾನರ್ ಈಗಲೇ ತೆರೆಯಿರಿ',
      appUsageSteps: [
        _GuidelineCardItem(
          title: '1. ಸರಿಯಾದ ಸ್ಕ್ಯಾನ್ ಮೋಡ್ ಆಯ್ಕೆಮಾಡಿ (URL, QR, Screenshot, PDF, Text)',
          description:
              'ಉದ್ಯೋಗ ಲಿಂಕ್, WhatsApp ಸಂದೇಶ, ಆಫರ್ PDF ಅಥವಾ QR ಕೋಡ್ ಬಂದರೆ Scans ಗೆ ಹೋಗಿ ಸರಿಯಾದ ಟ್ಯಾಬ್ ಆಯ್ಕೆಮಾಡಿ ಮೊದಲು ಸ್ಕ್ಯಾನ್ ಮಾಡಿ.',
          icon: Icons.radar_rounded,
          color: Color(0xFF0D9488),
        ),
        _GuidelineCardItem(
          title: '2. Risk Score, Warning Signs ಮತ್ತು Evidence ಪರಿಶೀಲಿಸಿ',
          description:
              'AI ವರದಿಯು ಸಂದೇಶ ಅಥವಾ ಲಿಂಕ್‌ನಲ್ಲಿರುವ ಅನುಮಾನಾಸ್ಪದ ಅಂಶಗಳು, ಅಪಾಯದ ಮಟ್ಟ ಮತ್ತು ಮುಂದಿನ ಕ್ರಮವನ್ನು ಸ್ಪಷ್ಟವಾಗಿ ತೋರಿಸುತ್ತದೆ.',
          icon: Icons.fact_check_rounded,
          color: Color(0xFF2563EB),
        ),
        _GuidelineCardItem(
          title: '3. Follow-up ಪ್ರಶ್ನೆ ಕೇಳಿ ಮತ್ತು PDF ಹಂಚಿಕೊಳ್ಳಿ',
          description:
              'ಯಾವುದಾದರೂ ನಿಯಮದ ಬಗ್ಗೆ ಸಂದೇಹವಿದ್ದರೆ ಚಾಟ್ ಬಾಕ್ಸ್‌ನಲ್ಲಿ ಪ್ರಶ್ನೆ ಕೇಳಿ, ವರದಿ ಉಳಿಸಿ ಅಥವಾ PDF ವರದಿಯನ್ನು ಹಂಚಿಕೊಳ್ಳಿ.',
          icon: Icons.forum_outlined,
          color: Color(0xFF7C3AED),
        ),
        _GuidelineCardItem(
          title: '4. Scan Activity ನಲ್ಲಿ ಹಳೆಯ ಸ್ಕ್ಯಾನ್‌ಗಳನ್ನು ನೋಡಿ',
          description:
              'ಉಳಿಸಿದ ಎಲ್ಲಾ ಸ್ಕ್ಯಾನ್‌ಗಳು Scan Activity ನಲ್ಲಿ ಇರುತ್ತವೆ. High Risk, Moderate Risk ಅಥವಾ Safe ಫಿಲ್ಟರ್ ಮೂಲಕ ಸುಲಭವಾಗಿ ಪರಿಶೀಲಿಸಬಹುದು.',
          icon: Icons.history_rounded,
          color: Color(0xFFD97706),
        ),
      ],
      redFlags: [
        _GuidelineCardItem(
          title: 'ನೋಂದಣಿ, ತರಬೇತಿ, ಕಿಟ್ ಅಥವಾ ಠೇವಣಿ ಶುಲ್ಕ',
          description:
              'ನಿಜವಾದ ಕಂಪನಿಗಳು ಸಂದರ್ಶನ, ಆಫರ್ ಲೆಟರ್, ID ಕಾರ್ಡ್, ಕಿಟ್ ಅಥವಾ ಲ್ಯಾಪ್‌ಟಾಪ್‌ಗಾಗಿ ಹಣ ಕೇಳುವುದಿಲ್ಲ.',
          icon: Icons.payments_outlined,
          color: Color(0xFFEF4444),
        ),
        _GuidelineCardItem(
          title: 'ಕೇವಲ Telegram ಅಥವಾ WhatsApp ಸಂದರ್ಶನ/ಆಯ್ಕೆ',
          description:
              'ಸರಿಯಾದ ಸಂದರ್ಶನ ಅಥವಾ ಅಧಿಕೃತ ಇಮೇಲ್ ಇಲ್ಲದೆ ಕೇವಲ ಚಾಟ್ ಮೂಲಕ ತಕ್ಷಣ ಆಯ್ಕೆ ಎಂದು ಹೇಳಿದರೆ ಎಚ್ಚರದಿಂದಿರಿ.',
          icon: Icons.chat_bubble_outline_rounded,
          color: Color(0xFFF97316),
        ),
        _GuidelineCardItem(
          title: 'ನಕಲಿ ಡೊಮೇನ್‌ಗಳು ಮತ್ತು ಉಚಿತ ಇಮೇಲ್ ID',
          description:
              'ದೊಡ್ಡ ಕಂಪನಿಯ ಹೆಸರಿನಲ್ಲಿ ಬರುವ ಇಮೇಲ್‌ನಲ್ಲಿ ತಪ್ಪಾದ ಕಾಗುಣಿತ ಅಥವಾ ಉಚಿತ ಇಮೇಲ್ ID ಇದ್ದರೆ ಜಾಗರೂಕರಾಗಿರಿ.',
          icon: Icons.alternate_email_rounded,
          color: Color(0xFFEAB308),
        ),
        _GuidelineCardItem(
          title: 'ಸುಲಭ ಕೆಲಸಕ್ಕೆ ಭಾರಿ ಸಂಬಳ + ಅವಸರದ ಒತ್ತಡ',
          description:
              '"ಸ್ವಲ್ಪ ಸಮಯದಲ್ಲೇ ಹಣ ಪಾವತಿಸಿ ಇಲ್ಲದಿದ್ದರೆ ಆಫರ್ ಹೋಗುತ್ತದೆ" ಎಂಬ ಒತ್ತಡ ವಂಚನೆಯ ಲಕ್ಷಣವಾಗಿದೆ.',
          icon: Icons.timer_outlined,
          color: Color(0xFFEC4899),
        ),
      ],
      comparisons: [
        _ComparisonPair(
          redFlagExample: 'ಆಫರ್ ಲೆಟರ್ ಪಡೆಯಲು ಈಗಲೇ UPI ಮೂಲಕ ₹999 ಶುಲ್ಕ ಪಾವತಿಸಿ.',
          safeExample: 'ನೇಮಕಾತಿ ಪ್ರಕ್ರಿಯೆಯಲ್ಲಿ ಯಾವುದೇ ಶುಲ್ಕವಿಲ್ಲ; ಆಫರ್ ಲೆಟರ್ ಅಧಿಕೃತವಾಗಿ ಬರುತ್ತದೆ.',
        ),
        _ComparisonPair(
          redFlagExample: 'ಅಪರಿಚಿತ Telegram ಖಾತೆಯಿಂದ ಸಂದೇಶ, ಕಂಪನಿಯ ಅಧಿಕೃತ ಮಾಹಿತಿ ಇಲ್ಲ.',
          safeExample: 'ಅಧಿಕೃತ ಕಂಪನಿ ಇಮೇಲ್ ಮೂಲಕ ಸಂಪರ್ಕ ಮತ್ತು ಕೆರಿಯರ್ ಪುಟದಲ್ಲಿ ಖಚಿತತೆ.',
        ),
        _ComparisonPair(
          redFlagExample: 'ಖಾತೆ ಪರಿಶೀಲನೆ ಹೆಸರಿನಲ್ಲಿ OTP, UPI PIN ಅಥವಾ ಸ್ಕ್ರೀನ್ ಶೇರಿಂಗ್ ಕೇಳುವುದು.',
          safeExample: 'OTP ಅಥವಾ PIN ಯಾರಿಗೂ ನೀಡಬೇಡಿ; ಅಧಿಕೃತ ಆನ್‌ಬೋರ್ಡಿಂಗ್‌ನಲ್ಲಿ ಮಾತ್ರ ವಿವರ ನೀಡಿ.',
        ),
      ],
      safetySteps: [
        'ಉದ್ಯೋಗದ ಮಾಹಿತಿಯನ್ನು ಕಂಪನಿಯ ಅಧಿಕೃತ ಕೆರಿಯರ್ ವೆಬ್‌ಸೈಟ್‌ನಲ್ಲಿ ಖಚಿತಪಡಿಸಿಕೊಳ್ಳಿ.',
        'LinkedIn ನಲ್ಲಿ ನೇಮಕಾತಿ ವ್ಯಕ್ತಿ ಮತ್ತು ಕಂಪನಿಯ ಪ್ರೊಫೈಲ್ ಪರಿಶೀಲಿಸಿ.',
        'ಅನುಮಾನಾಸ್ಪದ ಲಿಂಕ್, ಸಂದೇಶ ಅಥವಾ PDF ಅನ್ನು ಮೊದಲು JobGuard AI ನಲ್ಲಿ ಸ್ಕ್ಯಾನ್ ಮಾಡಿ.',
        'OTP, ಬ್ಯಾಂಕ್ PIN, ಕಾರ್ಡ್ ವಿವರಗಳು ಅಥವಾ ಸ್ಕ್ರೀನ್ ಶೇರಿಂಗ್ ಹಂಚಿಕೊಳ್ಳಬೇಡಿ.',
      ],
    ),
  };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryText =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final surfaceBg =
        isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final accent =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
    final content = _contentByLang[_selectedLanguage]!;

    return Scaffold(
      backgroundColor: surfaceBg,
      appBar: AppBar(
        elevation: 0,
        title: Text(
          content.pageTitle,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                // Top Banner + Language Switcher
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [const Color(0xFF134E4A), const Color(0xFF1E293B)]
                          : [const Color(0xFFE6FFFA), Colors.white],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: accent.withOpacity(0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: Colors.orangeAccent.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: AnimatedBuilder(
                              animation: _pulseController,
                              builder: (context, child) {
                                final glow = 8 + (_pulseController.value * 12);
                                return Container(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.tealAccent.withOpacity(0.10 + _pulseController.value * 0.20),
                                        blurRadius: glow,
                                        spreadRadius: _pulseController.value * 2,
                                      ),
                                    ],
                                  ),
                                  child: child,
                                );
                              },
                              child: const Icon(
                                Icons.shield_rounded,
                                color: Colors.orangeAccent,
                                size: 30,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  content.pageTitle,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: primaryText,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  content.pageSubtitle,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Icon(Icons.translate_rounded, size: 18, color: accent),
                          const SizedBox(width: 6),
                          Text(
                            content.languageLabel,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: secondaryText,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: GuidelineLanguage.values.map((lang) {
                          final selected = _selectedLanguage == lang;
                          return ChoiceChip(
                            label: Text(lang.nativeLabel),
                            selected: selected,
                            selectedColor: accent,
                            labelStyle: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                              color: selected
                                  ? (isDark ? Colors.black : Colors.white)
                                  : primaryText,
                            ),
                            onSelected: (_) {
                              setState(() => _selectedLanguage = lang);
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),

                // Interactive App Guide Section
                const SizedBox(height: 22),
                Text(
                  content.appGuideHeading,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: primaryText,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  content.appGuideSubtitle,
                  style: TextStyle(fontSize: 12.5, color: secondaryText),
                ),
                const SizedBox(height: 12),

                ...List.generate(content.appUsageSteps.length, (index) {
                  final step = content.appUsageSteps[index];
                  final isExpanded = _activeGuideStep == index;

                  return GestureDetector(
                    onTap: () => setState(() => _activeGuideStep = index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isExpanded
                            ? step.color.withOpacity(isDark ? 0.16 : 0.08)
                            : cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isExpanded
                              ? step.color
                              : secondaryText.withOpacity(0.18),
                          width: isExpanded ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: step.color.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(step.icon, color: step.color, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  step.title,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: primaryText,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  step.description,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.45,
                                    color: secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),

                // Red Flags Section
                const SizedBox(height: 14),
                Text(
                  content.redFlagsHeading,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: primaryText,
                  ),
                ),
                const SizedBox(height: 10),
                ...content.redFlags.map((flag) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: flag.color.withOpacity(0.32)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: flag.color.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(flag.icon, color: flag.color, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                flag.title,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: primaryText,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                flag.description,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                // Scam vs Genuine Comparison
                const SizedBox(height: 14),
                Text(
                  content.comparisonHeading,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: primaryText,
                  ),
                ),
                const SizedBox(height: 10),
                ...content.comparisons.map((pair) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: secondaryText.withOpacity(0.18)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.cancel_rounded,
                              size: 18,
                              color: Color(0xFFEF4444),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    content.fakeColLabel,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFEF4444),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    pair.redFlagExample,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.38,
                                      color: primaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 18),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 18,
                              color: Color(0xFF10B981),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    content.genuineColLabel,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    pair.safeExample,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.38,
                                      color: primaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),

                // Practical Safety Steps
                const SizedBox(height: 10),
                Text(
                  content.safetyStepsHeading,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: primaryText,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: accent.withOpacity(0.35)),
                  ),
                  child: Column(
                    children: content.safetySteps
                        .map(
                          (step) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.verified_user_rounded,
                                  size: 18,
                                  color: accent,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    step,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.4,
                                      color: primaryText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),

                // Interactive Safety Lab: checklist + mini quiz
                const SizedBox(height: 22),
                _buildSafetyLab(
                  isDark: isDark,
                  primaryText: primaryText,
                  secondaryText: secondaryText,
                  cardBg: cardBg,
                  accent: accent,
                ),

                // What To Do If Already Targeted
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withOpacity(isDark ? 0.14 : 0.08),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFFEF4444).withOpacity(0.45),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.support_agent_rounded,
                        color: Color(0xFFEF4444),
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              content.emergencyNoteTitle,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: primaryText,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              content.emergencyNoteBody,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.42,
                                color: secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSafetyLab({
    required bool isDark,
    required Color primaryText,
    required Color secondaryText,
    required Color cardBg,
    required Color accent,
  }) {
    final progress = _checkedSafetyItems.length / 5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.radar_rounded, color: Color(0xFF22D3EE)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'INTERACTIVE SAFETY LAB',
                style: TextStyle(
                  color: primaryText,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                  fontSize: 14,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF22D3EE).withOpacity(.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text('LIVE TRAINING', style: TextStyle(color: Color(0xFF0891B2), fontSize: 9, fontWeight: FontWeight.w900)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? const [Color(0xFF172554), Color(0xFF312E81), Color(0xFF164E63)]
                  : const [Color(0xFFE0F2FE), Color(0xFFEDE9FE), Color(0xFFCCFBF1)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF22D3EE).withOpacity(.35)),
            boxShadow: [
              BoxShadow(color: const Color(0xFF06B6D4).withOpacity(isDark ? .12 : .08), blurRadius: 24, offset: const Offset(0, 10)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.fact_check_rounded, color: Color(0xFF0891B2), size: 23),
                  const SizedBox(width: 9),
                  Expanded(child: Text('Your pre-apply safety checklist', style: TextStyle(color: primaryText, fontSize: 15, fontWeight: FontWeight.w900))),
                  Text('${_checkedSafetyItems.length}/5', style: TextStyle(color: primaryText, fontWeight: FontWeight.w900)),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: Colors.white.withOpacity(.35),
                  valueColor: const AlwaysStoppedAnimation(Color(0xFF0891B2)),
                ),
              ),
              const SizedBox(height: 8),
              Text('Tick each action after you have personally verified it.', style: TextStyle(color: secondaryText, fontSize: 11.5)),
              const SizedBox(height: 10),
              ...[
                'I found the vacancy on the company’s official careers website.',
                'I checked the recruiter’s email domain and identity independently.',
                'I was not asked to pay an interview, registration or offer fee.',
                'I have not shared any OTP, UPI PIN, password or remote access.',
                'I checked the job role, salary, location and written terms.',
              ].asMap().entries.map((entry) {
                final checked = _checkedSafetyItems.contains(entry.key);
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: checked ? const Color(0xFF10B981).withOpacity(.12) : Colors.white.withOpacity(isDark ? .05 : .55),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: checked ? const Color(0xFF10B981).withOpacity(.5) : Colors.white.withOpacity(.18)),
                  ),
                  child: CheckboxListTile(
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: const Color(0xFF059669),
                    value: checked,
                    onChanged: (value) => setState(() {
                      if (value == true) { _checkedSafetyItems.add(entry.key); }
                      else { _checkedSafetyItems.remove(entry.key); }
                    }),
                    title: Text(entry.value, style: TextStyle(color: primaryText, fontSize: 11.5, height: 1.3, fontWeight: FontWeight.w600)),
                  ),
                );
              }),
              if (_checkedSafetyItems.length == 5)
                const Padding(
                  padding: EdgeInsets.only(top: 5),
                  child: Row(children: [Icon(Icons.verified_rounded, color: Color(0xFF059669), size: 18), SizedBox(width: 7), Expanded(child: Text('Checklist completed — these checks reduce risk, but do not guarantee a job offer is genuine.', style: TextStyle(color: Color(0xFF059669), fontSize: 11, fontWeight: FontWeight.w800)))]),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(.38)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.psychology_alt_rounded, color: Color(0xFF8B5CF6), size: 23),
                const SizedBox(width: 8),
                Expanded(child: Text(_quizFinished ? 'QUIZ RESULT' : 'AI SCAM SPOTTER QUIZ', style: TextStyle(color: primaryText, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: .6))),
                if (!_quizLoading && _quizQuestions.isNotEmpty)
                  Text(_quizFinished ? 'DONE' : '${_quizIndex + 1}/${_quizQuestions.length}', style: const TextStyle(color: Color(0xFF8B5CF6), fontWeight: FontWeight.w900, fontSize: 11)),
              ]),
              const SizedBox(height: 12),
              if (_quizLoading) ...[
                const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())),
                Center(child: Text('Groq AI is preparing 10 fresh questions...', style: TextStyle(color: secondaryText, fontSize: 12))),
              ] else if (_quizError != null) ...[
                Text('Could not load the AI quiz. $_quizError', style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12, height: 1.4)),
                const SizedBox(height: 10),
                Center(child: OutlinedButton.icon(onPressed: _loadNewQuiz, icon: const Icon(Icons.refresh_rounded), label: const Text('Try loading again'))),
              ] else if (_quizFinished) ...[
                Center(child: Icon(_quizScore >= 8 ? Icons.emoji_events_rounded : Icons.school_rounded, color: const Color(0xFF8B5CF6), size: 52)),
                const SizedBox(height: 8),
                Center(child: Text(_quizScore >= 7 ? 'Congratulations!' : 'Quiz Completed!', style: TextStyle(color: primaryText, fontSize: 21, fontWeight: FontWeight.w900))),
                const SizedBox(height: 5),
                Center(child: Text('Your Score', style: TextStyle(color: secondaryText, fontSize: 12, fontWeight: FontWeight.w600))),
                const SizedBox(height: 3),
                Center(child: Text('$_quizScore / ${_quizQuestions.length}', style: const TextStyle(color: Color(0xFF8B5CF6), fontSize: 32, fontWeight: FontWeight.w900))),
                const SizedBox(height: 5),
                Center(child: Text(_quizScore == 10 ? 'Perfect score! You spotted every red flag.' : _quizScore >= 7 ? 'Great work! You have strong scam-awareness skills.' : 'Good effort! Review the safety guidelines and try again.', textAlign: TextAlign.center, style: TextStyle(color: secondaryText, fontSize: 12))),
                const SizedBox(height: 14),
                SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _loadNewQuiz, icon: const Icon(Icons.restart_alt_rounded), label: const Text('Restart Quiz'))),
              ] else ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: LinearProgressIndicator(value: (_quizIndex + 1) / _quizQuestions.length, minHeight: 6, backgroundColor: secondaryText.withOpacity(.12), valueColor: const AlwaysStoppedAnimation(Color(0xFF8B5CF6))),
                ),
                const SizedBox(height: 12),
                Text(_quizQuestions[_quizIndex]['question'] as String, style: TextStyle(color: primaryText, fontSize: 13, fontWeight: FontWeight.w800, height: 1.4)),
                const SizedBox(height: 10),
                ...(_quizQuestions[_quizIndex]['options'] as List<String>).asMap().entries.map((entry) {
                  final selected = _selectedQuizAnswer == entry.key;
                  final answered = _selectedQuizAnswer != null;
                  final correctText = _quizQuestions[_quizIndex]['correctAnswer'] as String;
                  final isCorrect = entry.value == correctText;
                  final isSelectedCorrect = selected && isCorrect;
                  final bg = answered && isCorrect ? const Color(0xFF10B981).withOpacity(.13) : selected ? const Color(0xFFEF4444).withOpacity(.12) : Colors.transparent;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13), border: Border.all(color: answered && isCorrect ? const Color(0xFF10B981) : selected ? const Color(0xFFEF4444) : secondaryText.withOpacity(.20))),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: answered ? null : () => setState(() {
                          _selectedQuizAnswer = entry.key;
                          // Evaluate the tapped option at tap time. The previous
                          // code checked `selected` before the tap, so it was
                          // always false and the score never increased.
                          if (entry.value == correctText) _quizScore++;
                        }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          child: Row(children: [
                            Icon(answered && isCorrect ? Icons.check_circle_rounded : selected ? Icons.cancel_rounded : Icons.circle_outlined, size: 18, color: answered && isCorrect ? const Color(0xFF10B981) : selected ? const Color(0xFFEF4444) : secondaryText),
                            const SizedBox(width: 9),
                            Expanded(child: Text(entry.value, style: TextStyle(color: primaryText, fontSize: 11.5, fontWeight: FontWeight.w600))),
                          ]),
                        ),
                      ),
                    ),
                  );
                }),
                if (_selectedQuizAnswer != null) ...[
                  const SizedBox(height: 5),
                  Text(_quizQuestions[_quizIndex]['explanation'] as String, style: const TextStyle(color: Color(0xFF0D9488), fontSize: 11.5, height: 1.4, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 9),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: () => setState(() {
                        if (_quizIndex == _quizQuestions.length - 1) { _quizFinished = true; }
                        else { _quizIndex++; _selectedQuizAnswer = null; }
                      }),
                      child: Text(_quizIndex == _quizQuestions.length - 1 ? 'View result' : 'Next question'),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

}