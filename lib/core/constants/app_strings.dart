/// All UI string constants for OpenDur.
/// Single source of truth — no hard-coded strings in widget files.
abstract final class AppStrings {
  // ── App identity ──────────────────────────────────────────────────────────
  static const String appName = 'OpenDur';
  static const String appTagline = 'Your money. Your future. On autopilot.';
  static const String assistantName = 'Dur';

  // ── Three-box names (brand terms — do not rename) ─────────────────────────
  static const String billsVaultName = 'Bills Vault';
  static const String savingsCoreName = 'Savings Core';
  static const String investmentWalletName = 'Investment Wallet';

  // ── Auth ──────────────────────────────────────────────────────────────────
  static const String signInWithGoogle = 'Continue with Google';
  static const String signInWithEmail = 'Continue with Email';
  static const String signOut = 'Sign out';
  static const String email = 'Email';
  static const String password = 'Password';
  static const String createAccount = 'Create Account';
  static const String alreadyHaveAccount = 'Already have an account? Sign in';

  // ── Onboarding ────────────────────────────────────────────────────────────
  static const String onboarding1Title = 'Your money, in three smart boxes';
  static const String onboarding1Body =
      'OpenDur automatically splits every income you record into Bills, Savings, and Investments — in strict priority order.';
  static const String onboarding2Title = 'Set your income source';
  static const String onboarding2Body =
      'Tell us your primary currency and where your income comes from. You can add multiple sources anytime.';
  static const String onboarding3Title = 'Configure your split';
  static const String onboarding3Body =
      'Choose how OpenDur allocates your money. Bills always go first. You control the rest.';
  static const String getStarted = 'Get Started';
  static const String next = 'Next';
  static const String skip = 'Skip';

  // ── Dashboard ─────────────────────────────────────────────────────────────
  static const String goodMorning = 'Good morning';
  static const String goodAfternoon = 'Good afternoon';
  static const String goodEvening = 'Good evening';
  static const String netWorth = 'Net Worth';
  static const String lastIncome = 'Last income';
  static const String recordIncome = '+ Record income';
  static const String daysAgo = 'days ago';
  static const String today = 'Today';
  static const String yesterday = 'Yesterday';

  // ── Bills ─────────────────────────────────────────────────────────────────
  static const String bills = 'Bills';
  static const String addBill = 'Add Bill';
  static const String editBill = 'Edit Bill';
  static const String markPaid = 'Mark Paid';
  static const String markUnpaid = 'Mark Unpaid';
  static const String dueIn = 'Due in';
  static const String overdue = 'Overdue';
  static const String paid = 'Paid';
  static const String upcoming = 'Upcoming';
  static const String billName = 'Bill name';
  static const String amount = 'Amount';
  static const String frequency = 'Frequency';
  static const String dueDate = 'Due Date';
  static const String category = 'Category';
  static const String notes = 'Notes';
  static const String reminderDaysBefore = 'Remind me (days before)';
  static const String autoPay = 'Auto-pay';

  // ── Savings ───────────────────────────────────────────────────────────────
  static const String savings = 'Savings';
  static const String addGoal = 'Add Goal';
  static const String editGoal = 'Edit Goal';
  static const String goalName = 'Goal name';
  static const String targetAmount = 'Target amount';
  static const String deadline = 'Deadline (optional)';
  static const String priority = 'Priority';
  static const String addFunds = 'Add Funds';
  static const String goalCompleted = 'Goal completed!';
  static const String emergencyFund = 'Emergency Fund';
  static const String savingsTarget = 'Savings target';
  static const String of = 'of';

  // ── Investments ───────────────────────────────────────────────────────────
  static const String investments = 'Investments';
  static const String addInvestment = 'Add Investment';
  static const String editInvestment = 'Edit Investment';
  static const String portfolioValue = 'Portfolio Value';
  static const String totalRoi = 'Total ROI';
  static const String capitalInvested = 'Capital Invested';
  static const String currentValue = 'Current Value';
  static const String annualisedReturn = 'Annualised Return';
  static const String matureIn = 'Matures in';
  static const String days = 'days';
  static const String matured = 'Matured';
  static const String institution = 'Institution';
  static const String interestRate = 'Interest Rate (% p.a.)';
  static const String maturityDate = 'Maturity Date';
  static const String purchaseDate = 'Purchase Date';
  static const String units = 'Units';
  static const String pricePerUnit = 'Price per unit';
  static const String targetAllocation = 'Target allocation %';

  // ── Income ────────────────────────────────────────────────────────────────
  static const String recordIncomeTitle = 'Record Income';
  static const String incomeAmount = 'Amount received';
  static const String incomeSource = 'Source';
  static const String description = 'Description (optional)';
  static const String allocateNow = 'Allocate Now';
  static const String allocationResult = 'Income Split';
  static const String toBillsVault = 'to Bills Vault';
  static const String toSavingsCore = 'to Savings Core';
  static const String toInvestmentWallet = 'to Investment Wallet';
  static const String unallocated = 'Unallocated buffer';
  static const String done = 'Done';
  static const String incomeHistory = 'Income History';

  // ── Dur AI ────────────────────────────────────────────────────────────────
  static const String askDur = 'Ask Dur anything…';
  static const String durTyping = 'Dur is thinking…';
  static const String uploadStatement = 'Upload bank statement (CSV)';
  static const String statementLoaded = 'Bank statement loaded';
  static const String quickPrompt1 = 'Give me a full financial health check';
  static const String quickPrompt2 = 'Where am I overspending?';
  static const String quickPrompt3 = 'Can I afford to send UGX 200,000?';
  static const String quickPrompt4 = 'What bills are due this week?';
  static const String quickPrompt5 = 'How is my savings progress?';

  // ── Settings ──────────────────────────────────────────────────────────────
  static const String settings = 'Settings';
  static const String profile = 'Profile';
  static const String currency = 'Currency';
  static const String allocationRules = 'Allocation Rules';
  static const String investmentTargets = 'Investment Targets';
  static const String notifications = 'Notifications';
  static const String bankIntegration = 'Bank Integration';
  static const String aboutOpenDur = 'About OpenDur';
  static const String bankComingSoon =
      'Coming soon: connect MTN Mobile Money, Airtel Money, and your bank.';

  // ── Common ────────────────────────────────────────────────────────────────
  static const String save = 'Save';
  static const String cancel = 'Cancel';
  static const String delete = 'Delete';
  static const String edit = 'Edit';
  static const String confirm = 'Confirm';
  static const String confirmDelete = 'Delete this item?';
  static const String confirmDeleteBody =
      'This action cannot be undone.';
  static const String loading = 'Loading…';
  static const String retry = 'Retry';
  static const String nothingHere = 'Nothing here yet';
  static const String somethingWentWrong = 'Something went wrong';
  static const String tryAgain = 'Try again';
  static const String currencyUgx = 'UGX';
  static const String currencyUsd = 'USD';
  static const String currencyJpy = 'JPY';
}
