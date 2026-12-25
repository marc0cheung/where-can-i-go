import type { Continent, ResolvedLanguage, VisaCategory } from '../domain/types';

export type TranslationDict = {
  appTitle: string;
  loading: string;
  reloadBtn: string;
  initError: string;
  retry: string;
  loadErrorRetry: string;
  storageSaveError: string;
  // Passports
  choosePassport: string;
  choosePassportSubtitle: string;
  passportShort: string;
  continue: string;
  // Tabs & Navigation
  tabOverview: string;
  tabVisas: string;
  tabTravels: string;
  primaryNav: string;
  halfHeight: string;
  collapsePanel: string;
  expandPanel: string;
  togglePanelHeight: string;
  // Categories
  catVisaFree: string;
  catVOA: string;
  catETA: string;
  catMyVisa: string;
  totalAccessible: string;
  entryFilter: string;
  continentFilter: string;
  visitedFilter: string;
  savedPersonalVisas: string;
  allTimeTravels: string;
  countriesVisited: string;
  countryVisited: string;
  wishlistEyebrow: string;
  countriesAdded: string;
  countryAdded: string;
  tripsPlanned: string;
  tripPlanned: string;
  daysPlanned: string;
  whereIWantToGo: string;
  logAVisit: string;
  countriesHeading: string;
  diceLongPressHint: string;
  diceCoachmarkText: string;
  gotIt: string;
  // Filters
  searchPlaceholder: string;
  clearSearch: string;
  all: string;
  been: string;
  notYet: string;
  allContinents: string;
  noMatchingCountries: string;
  clearFilters: string;
  // Country Detail
  notesLabel: string;
  countryActions: string;
  markBeen: string;
  beenActive: string;
  addWishlist: string;
  inWishlist: string;
  addVisa: string;
  searchWeb: string;
  noEntryData: string;
  // My Visas
  myVisasTitle: string;
  myVisasEmpty: string;
  myVisasEmptyDesc: string;
  addVisaBtn: string;
  editVisa: string;
  deleteVisa: string;
  visaCountry: string;
  visaType: string;
  visaTypePlaceholder: string;
  visaDuration: string;
  visaDurationPlaceholder: string;
  visaExpiry: string;
  invalidExpiryDate: string;
  visaNotes: string;
  visaSchengenToggle: string;
  visaSchengenBadge: string;
  statusExpired: string;
  save: string;
  cancel: string;
  nativeOverviewNote: string;
  nativeVisaNote: string;
  nativeBeenNote: string;
  nativeWishlistNote: string;
  // Undo / Feedback
  undo: string;
  visaDeleted: string;
  visitsRemoved: string;
  wishlistRemoved: string;
  addedDuplicateVisit: string;
  // Travels
  travelsBeen: string;
  travelsWishlist: string;
  whereIveBeen: string;
  countriesLabel: string;
  countryLabel: string;
  tripsLabel: string;
  tripLabel: string;
  continentsLabel: string;
  continentLabel: string;
  daysLabel: string;
  close: string;
  firstTrip: string;
  latestTrip: string;
  addWishlistBtn: string;
  noVisitsYet: string;
  noVisitsDesc: string;
  noWishlistYet: string;
  noWishlistDesc: string;
  remove: string;
  // Travel Passport modal
  passportModalTitle: string;
  layoutCard: string;
  layoutStory: string;
  backdrop: string;
  backdropNight: string;
  backdropSunset: string;
  backdropSand: string;
  backdropBlack: string;
  backdropWhite: string;
  showDates: string;
  showDays: string;
  showHandle: string;
  shareBtn: string;
  downloadBtn: string;
  downloadPng: string;
  copyBtn: string;
  copiedToast: string;
  clipboardFallbackDownload: string;
  trackedWith: string;
  // Dice
  diceRoll: string;
  diceFilterTitle: string;
  diceContinents: string;
  diceAirlines: string;
  diceIncludeAll: string;
  diceIncludeAllDesc: string;
  diceEligibleCount: string;
  diceEmptyError: string;
  reset: string;
  // Settings
  passportLabel: string;
  activeVisa: string;
  activeVisas: string;
  countryCovered: string;
  countriesCovered: string;
  expiringSoonLabel: string;
  totalVisasLabel: string;
  statusActive: string;
  statusExpiring: string;
  statusUpcoming: string;
  moveToBeen: string;
  visitedBefore: string;
  settingsTitle: string;
  languageLabel: string;
  languageAuto: string;
  themeLabel: string;
  themeSystem: string;
  themeLight: string;
  themeDark: string;
  searchEngineLabel: string;
  backupSection: string;
  exportBackup: string;
  exportBackupDesc: string;
  importBackup: string;
  importBackupDesc: string;
  importPreviewTitle: string;
  importModeReplace: string;
  importModeMerge: string;
  importReplaceDesc: string;
  importMergeDesc: string;
  importSuccess: string;
  exportSuccess: string;
  backupInvalidError: string;
  unsupportedPassportError: string;
  backupTooLargeError: string;
  pwaTipTitle: string;
  pwaTipBody: string;
  nativeAppTitle: string;
  nativeAppBody: string;
  nativeAppFeatures: string[];
  disclaimerTitle: string;
  disclaimerBody: string;
  dataUpdated: string;
  creditsTitle: string;
  creditsBody: string;
  // Map Controls
  globeView: string;
  flatView: string;
  goToPassportCountry: string;
  zoomIn: string;
  zoomOut: string;
  // Continents
  continents: Record<Continent, string>;
  // Category helpers
  categoryLabels: Record<VisaCategory, string>;
  passportLabels: Record<string, string>;
  airlineLabels: Record<string, string>;
  visaTypeChips: string[];
};

const en: TranslationDict = {
  appTitle: 'Where Can I Go?',
  loading: 'Loading world map…',
  reloadBtn: 'Reload',
  initError: 'Could not load app data. Check your connection and try again.',
  retry: 'Retry',
  loadErrorRetry: 'Could not load data. Please try again.',
  storageSaveError: 'Could not save changes to browser storage.',
  choosePassport: 'Select Your Passport',
  choosePassportSubtitle:
    'See where you can travel visa-free in one glance. You can change this anytime.',
  passportShort: 'Passport',
  continue: 'Explore the World',
  tabOverview: 'Overview',
  tabVisas: 'My Visas',
  tabTravels: 'Travels',
  primaryNav: 'Primary navigation',
  halfHeight: 'Half height',
  collapsePanel: 'Collapse panel',
  expandPanel: 'Expand panel',
  togglePanelHeight: 'Toggle panel height',
  catVisaFree: 'Visa Free',
  catVOA: 'Visa on Arrival',
  catETA: 'ETA',
  catMyVisa: 'My Visas',
  totalAccessible: 'Total Accessible',
  entryFilter: 'Entry',
  continentFilter: 'Continent',
  visitedFilter: 'Visited?',
  savedPersonalVisas: 'Saved Personal Visas',
  allTimeTravels: 'All-Time Travels',
  countriesVisited: 'countries visited',
  countryVisited: 'country visited',
  wishlistEyebrow: 'Wishlist',
  countriesAdded: 'countries added',
  countryAdded: 'country added',
  tripsPlanned: 'trips planned',
  tripPlanned: 'trip planned',
  daysPlanned: 'Days Planned',
  whereIWantToGo: 'Where I Want to Go',
  logAVisit: 'Log a Visit',
  countriesHeading: 'Countries',
  diceLongPressHint: 'Tap to roll · Long-press for filters',
  diceCoachmarkText: 'Long-press the dice button to change dice options.',
  gotIt: 'Got it',
  searchPlaceholder: 'Search countries…',
  clearSearch: 'Clear search',
  all: 'All',
  been: 'Visited',
  notYet: 'Not Visited',
  allContinents: 'All Continents',
  noMatchingCountries: 'No Matching Countries',
  clearFilters: 'Clear Filters',
  notesLabel: 'Notes',
  countryActions: 'Country actions',
  markBeen: 'Mark Been',
  beenActive: 'Visited',
  addWishlist: 'Wishlist',
  inWishlist: 'Wishlisted',
  addVisa: 'Add Visa',
  searchWeb: 'Search',
  noEntryData: 'No bundled entry rule. Verify with official authorities before travel.',
  myVisasTitle: 'My Visas',
  myVisasEmpty: 'No personal visas yet.',
  myVisasEmptyDesc:
    'Tap “Add Visa” to save your visas and see unlocked countries on the globe.',
  addVisaBtn: 'Add Visa',
  editVisa: 'Edit Visa',
  deleteVisa: 'Delete',
  visaCountry: 'Issuing Country',
  visaType: 'Visa Type',
  visaTypePlaceholder: 'e.g., Single / Multiple / Student / Work',
  visaDuration: 'Duration per Visit',
  visaDurationPlaceholder: 'e.g., 90 days',
  visaExpiry: 'Expiry date',
  invalidExpiryDate: 'Please choose a valid expiry date.',
  visaNotes: 'Notes (optional)',
  visaSchengenToggle: 'Valid throughout the Schengen Area',
  visaSchengenBadge: 'Schengen Area',
  statusExpired: 'Expired',
  save: 'Save',
  cancel: 'Cancel',
  nativeOverviewNote:
    'Edit and customize entry policies for your passport, restore bundled defaults anytime, and enjoy swipe actions & full offline maps in the iOS & Android apps.',
  nativeVisaNote:
    'Encrypted offline storage for visa photos & PDF attachments (with camera scan and offline preview) is coming in the iOS & Android apps.',
  nativeBeenNote:
    'Log multiple visits per country with dates, length of stay, cities, purpose & notes, import flights from Flighty CSV, and swap offline Travel Cards with friends in the iOS & Android apps.',
  nativeWishlistNote:
    'Plan trips in detail with target dates, estimated days, cities, purpose & notes, and share your Wishlist offline with friends in the iOS & Android apps.',
  undo: 'Undo',
  visaDeleted: 'Visa deleted',
  visitsRemoved: 'Visits removed',
  wishlistRemoved: 'Removed from wishlist',
  addedDuplicateVisit: 'Logged another visit',
  travelsBeen: 'Been',
  travelsWishlist: 'Wishlist',
  whereIveBeen: "Where I've Been",
  countriesLabel: 'countries',
  countryLabel: 'country',
  tripsLabel: 'trips',
  tripLabel: 'trip',
  continentsLabel: 'Continents',
  continentLabel: 'continent',
  daysLabel: 'Days',
  close: 'Close',
  firstTrip: 'First trip',
  latestTrip: 'Latest trip',
  addWishlistBtn: 'Add to Wishlist',
  noVisitsYet: 'No countries logged yet',
  noVisitsDesc: 'Tap “Log a Visit” to add a country you’ve been to.',
  noWishlistYet: 'Your wishlist is empty',
  noWishlistDesc: 'Save destinations you dream of visiting next.',
  remove: 'Remove',
  passportModalTitle: 'Travel Passport',
  layoutCard: 'Card',
  layoutStory: 'Story (9:16)',
  backdrop: 'Backdrop',
  backdropNight: 'Night',
  backdropSunset: 'Sunset',
  backdropSand: 'Sand',
  backdropBlack: 'Black',
  backdropWhite: 'White',
  showDates: 'Show trip dates',
  showDays: 'Show days travelled',
  showHandle: 'Show @wherecanigo_app',
  shareBtn: 'Share',
  downloadBtn: 'Download PNG',
  downloadPng: 'PNG',
  copyBtn: 'Copy Image',
  copiedToast: 'Copied to clipboard!',
  clipboardFallbackDownload: 'Clipboard unavailable — downloaded PNG instead.',
  trackedWith: 'Tracked with Where Can I Go?',
  diceRoll: 'Random Destination',
  diceFilterTitle: 'Dice Options',
  diceContinents: 'Continents',
  diceAirlines: 'Airlines',
  diceIncludeAll: 'Include All Entry Requirements',
  diceIncludeAllDesc: 'Include ETA and visa-required countries in the draw.',
  diceEligibleCount: '{count} eligible destinations',
  diceEmptyError: 'No countries match your current passport and dice options.',
  reset: 'Reset',
  passportLabel: 'Passport',
  activeVisa: 'active visa',
  activeVisas: 'active visas',
  countryCovered: 'country covered',
  countriesCovered: 'countries covered',
  expiringSoonLabel: 'Expiring Soon',
  totalVisasLabel: 'Total Visas',
  statusActive: 'Active',
  statusExpiring: 'Expiring',
  statusUpcoming: 'Upcoming',
  moveToBeen: 'Mark Visited',
  visitedBefore: 'Visited before',
  settingsTitle: 'Settings',
  languageLabel: 'Language',
  languageAuto: 'Auto',
  themeLabel: 'Appearance',
  themeSystem: 'System',
  themeLight: 'Light',
  themeDark: 'Dark',
  searchEngineLabel: 'Search Engine',
  backupSection: 'Backup & Transfer',
  exportBackup: 'Export Data (.json)',
  exportBackupDesc: '100% compatible with iOS & Android v1 backup format.',
  importBackup: 'Import Data (.json)',
  importBackupDesc: 'Restore or merge records from the native app or another browser.',
  importPreviewTitle: 'Import Preview',
  importModeReplace: 'Replace Everything',
  importModeMerge: 'Merge New Records',
  importReplaceDesc: 'Overwrites current passport, visas, visits and wishlist with this file.',
  importMergeDesc: 'Keeps current passport and adds only records with new IDs.',
  importSuccess: 'Backup imported successfully!',
  exportSuccess: 'Backup file downloaded.',
  backupInvalidError: 'Could not read backup file. Make sure it is a valid v1 JSON backup.',
  unsupportedPassportError:
    'This backup uses a passport not supported on the web yet. Supported passports: HKG, MAC, CHN, TWN.',
  backupTooLargeError: 'Backup file is too large to import (max 5 MB / 5,000 records).',
  pwaTipTitle: 'Keep Your Records Safe',
  pwaTipBody:
    'Add this site to your Home Screen to prevent Safari from clearing offline data after 7 days, and export a JSON backup regularly.',
  nativeAppTitle: 'Full Experience on iOS & Android',
  nativeAppBody:
    'This web edition stays fast and lightweight for quick lookup. Download the native app when released and transfer your JSON backup seamlessly.',
  nativeAppFeatures: [
    'Edit & customize entry policies for your passport',
    'Encrypted offline visa photo & PDF attachments',
    'One-tap Flighty CSV flight log import',
    'Detailed multi-trip history, dates & travel journal',
    'Offline travel card swapping with friends',
  ],
  disclaimerTitle: 'Before You Travel',
  disclaimerBody:
    "Entry policies are maintained by hand and can be out of date. Use them for planning only, and always confirm the current rules with the destination's authorities and your airline before you travel.",
  dataUpdated: 'Bundled entry policies last updated: {date}',
  creditsTitle: 'Acknowledgements & Sources',
  creditsBody:
    'Borders: Natural Earth 1:10m (Public Domain). Base map: OpenFreeMap / CARTO. Some policy summaries adapted from official immigration sources and Wikipedia (CC BY-SA 4.0).',
  globeView: '3D Globe',
  flatView: 'Flat Map',
  goToPassportCountry: 'Go to passport country',
  zoomIn: 'Zoom in',
  zoomOut: 'Zoom out',
  continents: {
    Africa: 'Africa',
    Asia: 'Asia',
    Europe: 'Europe',
    'North America': 'North America',
    'South America': 'South America',
    Oceania: 'Oceania',
  },
  categoryLabels: {
    visa_free: 'Visa Free',
    visa_on_arrival: 'Visa on Arrival',
    eta: 'ETA',
    my_visa: 'My Visa',
    visa_required: 'Visa Required',
  },
  passportLabels: {
    HKG: 'Hong Kong',
    MAC: 'Macao',
    CHN: 'China',
    TWN: 'Taiwan',
  },
  airlineLabels: {
    CX: 'Cathay Pacific',
    UO: 'HK Express',
  },
  visaTypeChips: ['Tourist', 'Schengen', 'Multiple-entry', 'Business', 'Student'],
};

const zhHant: TranslationDict = {
  appTitle: '跟住去邊度？',
  loading: '正在載入世界地圖…',
  reloadBtn: '重新載入',
  initError: '無法載入應用程式資料，請檢查網絡連線後再試。',
  retry: '重試',
  loadErrorRetry: '無法載入資料，請稍後再試。',
  storageSaveError: '無法將變更儲存至瀏覽器儲存空間。',
  choosePassport: '選擇你的護照',
  choosePassportSubtitle: '立即查看可免簽前往的國家與地區，之後可隨時切換。',
  passportShort: '護照',
  continue: '開始探索世界',
  tabOverview: '總覽',
  tabVisas: '我的簽證',
  tabTravels: '旅程',
  primaryNav: '主導覽列',
  halfHeight: '半高顯示',
  collapsePanel: '收合面板',
  expandPanel: '展開面板',
  togglePanelHeight: '切換面板高度',
  catVisaFree: '免簽',
  catVOA: '落地簽',
  catETA: '電子旅行授權（eTA）',
  catMyVisa: '我的簽證',
  totalAccessible: '可入境總數',
  entryFilter: '入境',
  continentFilter: '洲別',
  visitedFilter: '去過？',
  savedPersonalVisas: '已儲存的個人簽證',
  allTimeTravels: '所有旅程',
  countriesVisited: '個已到訪國家或地區',
  countryVisited: '個已到訪國家或地區',
  wishlistEyebrow: '願望清單',
  countriesAdded: '個已加入國家',
  countryAdded: '個已加入國家',
  tripsPlanned: '個計劃行程',
  tripPlanned: '個計劃行程',
  daysPlanned: '計劃天數',
  whereIWantToGo: '我想去的地方',
  logAVisit: '記錄到訪',
  countriesHeading: '國家或地區',
  diceLongPressHint: '點擊抽籤 · 長按篩選',
  diceCoachmarkText: '長按骰子按鈕即可更改篩選選項。',
  gotIt: '知道了',
  searchPlaceholder: '搜尋國家或地區…',
  clearSearch: '清除搜尋',
  all: '全部',
  been: '已到訪',
  notYet: '未到訪',
  allContinents: '所有洲別',
  noMatchingCountries: '沒有符合條件的國家',
  clearFilters: '清除篩選',
  notesLabel: '備註',
  countryActions: '國家操作',
  markBeen: '記錄到訪',
  beenActive: '已到訪',
  addWishlist: '願望清單',
  inWishlist: '已加入',
  addVisa: '新增簽證',
  searchWeb: '搜尋',
  noEntryData: '暫無內建入境規則，出發前請向官方機構確認最新規定。',
  myVisasTitle: '我的簽證',
  myVisasEmpty: '尚未新增個人簽證。',
  myVisasEmptyDesc: '點一下「新增簽證」以儲存您的簽證，並在地球儀上查看已解鎖的國家。',
  addVisaBtn: '新增簽證',
  editVisa: '編輯簽證',
  deleteVisa: '刪除',
  visaCountry: '簽發國家',
  visaType: '簽證類型',
  visaTypePlaceholder: '如：單次 / 多次 / 學生 / 工作',
  visaDuration: '每次停留期限',
  visaDurationPlaceholder: '如：90 天',
  visaExpiry: '到期日期',
  invalidExpiryDate: '請選擇有效的到期日期。',
  visaNotes: '備註（選填）',
  visaSchengenToggle: '適用整個神根區',
  visaSchengenBadge: '神根區',
  statusExpired: '已過期',
  save: '儲存',
  cancel: '取消',
  nativeOverviewNote:
    '自訂編輯護照的各國入境政策、隨時還原預設資料，以及快捷滑動操作與完整原生離線地圖體驗，將於 iOS 及 Android 原生 App 提供。',
  nativeVisaNote:
    '簽證相片與 PDF 附件的系統級離線加密保存及離線預覽，將於 iOS 及 Android 原生 App 提供。',
  nativeBeenNote:
    '記錄單國多次到訪的詳細日期、停留天數、地點與備註，一鍵匯入 Flighty 飛行紀錄，並與朋友離線交換旅行名片，將於 iOS 及 Android 原生 App 提供。',
  nativeWishlistNote:
    '規劃詳細行程日期、預估天數、地點、目的與備註，並透過旅行名片與朋友離線分享願望清單，將於 iOS 及 Android 原生 App 提供。',
  undo: '復原',
  visaDeleted: '已刪除簽證',
  visitsRemoved: '已移除到訪紀錄',
  wishlistRemoved: '已從願望清單移除',
  addedDuplicateVisit: '已新增一筆到訪紀錄',
  travelsBeen: '足跡',
  travelsWishlist: '願望清單',
  whereIveBeen: '我去過的地方',
  countriesLabel: '個國家或地區',
  countryLabel: '個國家或地區',
  tripsLabel: '次旅程',
  tripLabel: '次旅程',
  continentsLabel: '大洲',
  continentLabel: '大洲',
  daysLabel: '天數',
  close: '關閉',
  firstTrip: '首次旅程',
  latestTrip: '最近旅程',
  addWishlistBtn: '加入願望清單',
  noVisitsYet: '尚未記錄任何國家或地區',
  noVisitsDesc: '點一下「記錄到訪」新增您去過的國家或地區。',
  noWishlistYet: '願望清單目前是空的',
  noWishlistDesc: '點一下「加入願望清單」，收藏下一個夢想目的地。',
  remove: '移除',
  passportModalTitle: '旅行護照',
  layoutCard: '卡片',
  layoutStory: '限時動態 (9:16)',
  backdrop: '背景',
  backdropNight: '夜空',
  backdropSunset: '日落',
  backdropSand: '沙色',
  backdropBlack: '黑色',
  backdropWhite: '白色',
  showDates: '顯示旅程日期',
  showDays: '顯示旅行日數',
  showHandle: '顯示 @wherecanigo_app',
  shareBtn: '分享',
  downloadBtn: '下載 PNG',
  downloadPng: 'PNG',
  copyBtn: '複製圖片',
  copiedToast: '已複製到剪貼簿！',
  clipboardFallbackDownload: '無法使用剪貼簿，已改為下載 PNG。',
  trackedWith: '由 跟住去邊度？記錄',
  diceRoll: '隨機目的地',
  diceFilterTitle: '骰子選項',
  diceContinents: '大洲',
  diceAirlines: '航空公司',
  diceIncludeAll: '不限入境要求',
  diceIncludeAllDesc: '將電子旅行授權（eTA）與需要簽證的國家也納入抽籤。',
  diceEligibleCount: '共有 {count} 個符合條件的目的地',
  diceEmptyError: '沒有符合目前護照和骰子選項的國家。',
  reset: '重設',
  passportLabel: '護照',
  activeVisa: '張有效簽證',
  activeVisas: '張有效簽證',
  countryCovered: '個覆蓋國家',
  countriesCovered: '個覆蓋國家',
  expiringSoonLabel: '即將到期',
  totalVisasLabel: '簽證總數',
  statusActive: '有效',
  statusExpiring: '即將到期',
  statusUpcoming: '未生效',
  moveToBeen: '移至足跡',
  visitedBefore: '曾經到訪',
  settingsTitle: '設定',
  languageLabel: '語言',
  languageAuto: '跟隨系統',
  themeLabel: '外觀',
  themeSystem: '跟隨系統',
  themeLight: '淺色',
  themeDark: '深色',
  searchEngineLabel: '搜尋引擎',
  backupSection: '備份與資料轉移',
  exportBackup: '匯出資料 (.json)',
  exportBackupDesc: '與 iOS / Android v1 備份格式 100% 相容。',
  importBackup: '匯入資料 (.json)',
  importBackupDesc: '從原生 App 或其他瀏覽器還原或合併紀錄。',
  importPreviewTitle: '匯入預覽',
  importModeReplace: '完全取代現有資料',
  importModeMerge: '合併新紀錄',
  importReplaceDesc: '以備份檔覆蓋目前的護照、簽證、足跡與願望清單。',
  importMergeDesc: '保留目前護照，僅加入 ID 不重複的新紀錄。',
  importSuccess: '備份匯入成功！',
  exportSuccess: '已下載備份檔案。',
  backupInvalidError: '無法讀取備份檔，請確認為有效的 v1 JSON 備份。',
  unsupportedPassportError:
    '此備份使用的護照目前尚未於網頁版支援。網頁版支援：HKG、MAC、CHN、TWN。',
  backupTooLargeError: '備份檔過大，無法匯入（上限 5 MB / 5,000 筆紀錄）。',
  pwaTipTitle: '避免資料遺失的小提示',
  pwaTipBody:
    '在 iOS Safari 上請先「加入主畫面」，以免系統在 7 天後清除離線資料；亦建議定期匯出 JSON 備份。',
  nativeAppTitle: 'iOS 與 Android 原生 App 完整體驗',
  nativeAppBody:
    '網頁版專注於輕量快速查詢與分享。原生 App 上架後，只要匯入 JSON 備份即可無痛接續所有紀錄。',
  nativeAppFeatures: [
    '自訂編輯各國入境政策並隨時還原預設資料',
    '簽證相片與 PDF 附件的系統級離線加密保存',
    '一鍵匯入 Flighty CSV 飛行紀錄',
    '單國多次到訪紀錄、詳細日期與旅行日誌',
    '與朋友離線交換旅行名片',
  ],
  disclaimerTitle: '出發前須知',
  disclaimerBody:
    '入境資料由人手維護，可能並非最新，僅供規劃參考。出發前請務必向目的地政府部門及航空公司確認最新規定。',
  dataUpdated: '內建入境政策最後更新於：{date}',
  creditsTitle: '鳴謝與資料來源',
  creditsBody:
    '邊界資料：Natural Earth 1:10m（公有領域）。底圖：OpenFreeMap / CARTO。部分政策摘要整理自官方出入境機構與 Wikipedia（CC BY-SA 4.0）。',
  globeView: '3D 地球',
  flatView: '平面地圖',
  goToPassportCountry: '前往護照國家',
  zoomIn: '放大',
  zoomOut: '縮小',
  continents: {
    Africa: '非洲',
    Asia: '亞洲',
    Europe: '歐洲',
    'North America': '北美洲',
    'South America': '南美洲',
    Oceania: '大洋洲',
  },
  categoryLabels: {
    visa_free: '免簽',
    visa_on_arrival: '落地簽',
    eta: '電子旅行授權（eTA）',
    my_visa: '我的簽證',
    visa_required: '需要簽證',
  },
  passportLabels: {
    HKG: '香港',
    MAC: '澳門',
    CHN: '中國',
    TWN: '台灣',
  },
  airlineLabels: {
    CX: '國泰航空',
    UO: '香港快運',
  },
  visaTypeChips: ['旅遊', '神根', '多次入境', '商務', '留學'],
};

const zhHans: TranslationDict = {
  appTitle: '跟住去边度？',
  loading: '正在加载世界地图…',
  reloadBtn: '重新加载',
  initError: '无法加载应用数据，请检查网络连接后重试。',
  retry: '重试',
  loadErrorRetry: '无法加载数据，请稍后重试。',
  storageSaveError: '无法将更改保存到浏览器存储空间。',
  choosePassport: '选择你的护照',
  choosePassportSubtitle: '立即查看可免签前往的国家与地区，之后可随时切换。',
  passportShort: '护照',
  continue: '开始探索世界',
  tabOverview: '概览',
  tabVisas: '我的签证',
  tabTravels: '旅程',
  primaryNav: '主导航栏',
  halfHeight: '半高显示',
  collapsePanel: '收起面板',
  expandPanel: '展开面板',
  togglePanelHeight: '切换面板高度',
  catVisaFree: '免签',
  catVOA: '落地签',
  catETA: '电子旅行授权（eTA）',
  catMyVisa: '我的签证',
  totalAccessible: '可入境总数',
  entryFilter: '入境',
  continentFilter: '大洲',
  visitedFilter: '去过？',
  savedPersonalVisas: '已保存的个人签证',
  allTimeTravels: '所有旅程',
  countriesVisited: '个已到访国家或地区',
  countryVisited: '个已到访国家或地区',
  wishlistEyebrow: '心愿清单',
  countriesAdded: '个已加入国家',
  countryAdded: '个已加入国家',
  tripsPlanned: '个计划行程',
  tripPlanned: '个计划行程',
  daysPlanned: '计划天数',
  whereIWantToGo: '我想去的地方',
  logAVisit: '记录到访',
  countriesHeading: '国家或地区',
  diceLongPressHint: '点击抽签 · 长按筛选',
  diceCoachmarkText: '长按骰子按钮即可更改筛选选项。',
  gotIt: '知道了',
  searchPlaceholder: '搜索国家或地区…',
  clearSearch: '清除搜索',
  all: '全部',
  been: '已到访',
  notYet: '未到访',
  allContinents: '所有大洲',
  noMatchingCountries: '没有符合条件的国家',
  clearFilters: '清除筛选',
  notesLabel: '备注',
  countryActions: '国家操作',
  markBeen: '记录到访',
  beenActive: '已到访',
  addWishlist: '心愿清单',
  inWishlist: '已加入',
  addVisa: '添加签证',
  searchWeb: '搜索',
  noEntryData: '暂无内置入境规则，出发前请向官方机构确认最新规定。',
  myVisasTitle: '我的签证',
  myVisasEmpty: '尚未添加个人签证。',
  myVisasEmptyDesc: '轻点“添加签证”以保存您的签证，并在地球仪上查看已解锁的国家。',
  addVisaBtn: '添加签证',
  editVisa: '编辑签证',
  deleteVisa: '删除',
  visaCountry: '签发国家',
  visaType: '签证类型',
  visaTypePlaceholder: '如：单次 / 多次 / 学生 / 工作',
  visaDuration: '每次停留期限',
  visaDurationPlaceholder: '如：90 天',
  visaExpiry: '到期日期',
  invalidExpiryDate: '请选择有效的到期日期。',
  visaNotes: '备注（可选）',
  visaSchengenToggle: '适用整个申根区',
  visaSchengenBadge: '申根区',
  statusExpired: '已过期',
  save: '保存',
  cancel: '取消',
  nativeOverviewNote:
    '自定义编辑护照的各国入境政策、随时恢复默认数据，以及快捷滑动操作与完整原生离线地图体验，将在 iOS 及 Android 原生 App 提供。',
  nativeVisaNote:
    '签证照片与 PDF 附件的系统级离线加密保存及离线预览，将在 iOS 及 Android 原生 App 提供。',
  nativeBeenNote:
    '记录单国多次到访的详细日期、停留天数、地点与备注，一键导入 Flighty 飞行记录，并与朋友离线交换旅行名片，将在 iOS 及 Android 原生 App 提供。',
  nativeWishlistNote:
    '规划详细行程日期、预估天数、地点、目的与备注，并通过旅行名片与朋友离线分享心愿清单，将在 iOS 及 Android 原生 App 提供。',
  undo: '撤销',
  visaDeleted: '已删除签证',
  visitsRemoved: '已移除到访记录',
  wishlistRemoved: '已从心愿清单移除',
  addedDuplicateVisit: '已添加一条到访记录',
  travelsBeen: '足迹',
  travelsWishlist: '心愿清单',
  whereIveBeen: '我去过的地方',
  countriesLabel: '个国家或地区',
  countryLabel: '个国家或地区',
  tripsLabel: '次旅程',
  tripLabel: '次旅程',
  continentsLabel: '大洲',
  continentLabel: '大洲',
  daysLabel: '天数',
  close: '关闭',
  firstTrip: '首次旅程',
  latestTrip: '最近旅程',
  addWishlistBtn: '加入心愿清单',
  noVisitsYet: '尚未记录任何国家或地区',
  noVisitsDesc: '轻点“记录到访”添加您去过的国家或地区。',
  noWishlistYet: '心愿清单还是空的',
  noWishlistDesc: '轻点“加入心愿清单”，收藏下一个梦想目的地。',
  remove: '移除',
  passportModalTitle: '旅行护照',
  layoutCard: '卡片',
  layoutStory: '快拍 (9:16)',
  backdrop: '背景',
  backdropNight: '夜空',
  backdropSunset: '日落',
  backdropSand: '沙色',
  backdropBlack: '黑色',
  backdropWhite: '白色',
  showDates: '显示旅程日期',
  showDays: '显示旅行天数',
  showHandle: '显示 @wherecanigo_app',
  shareBtn: '分享',
  downloadBtn: '下载 PNG',
  downloadPng: 'PNG',
  copyBtn: '复制图片',
  copiedToast: '已复制到剪贴板！',
  clipboardFallbackDownload: '无法使用剪贴板，已改为下载 PNG。',
  trackedWith: '使用 跟住去边度？记录',
  diceRoll: '随机目的地',
  diceFilterTitle: '骰子选项',
  diceContinents: '大洲',
  diceAirlines: '航空公司',
  diceIncludeAll: '不限入境要求',
  diceIncludeAllDesc: '将电子旅行授权（eTA）与需要签证的国家也纳入抽签。',
  diceEligibleCount: '共有 {count} 个符合条件的目的地',
  diceEmptyError: '没有符合当前护照和骰子选项的国家。',
  reset: '重置',
  passportLabel: '护照',
  activeVisa: '张有效签证',
  activeVisas: '张有效签证',
  countryCovered: '个覆盖国家',
  countriesCovered: '个覆盖国家',
  expiringSoonLabel: '即将到期',
  totalVisasLabel: '签证总数',
  statusActive: '有效',
  statusExpiring: '即将到期',
  statusUpcoming: '未生效',
  moveToBeen: '移至足迹',
  visitedBefore: '曾经到访',
  settingsTitle: '设置',
  languageLabel: '语言',
  languageAuto: '跟随系统',
  themeLabel: '外观',
  themeSystem: '跟随系统',
  themeLight: '浅色',
  themeDark: '深色',
  searchEngineLabel: '搜索引擎',
  backupSection: '备份与数据转移',
  exportBackup: '导出数据 (.json)',
  exportBackupDesc: '与 iOS / Android v1 备份格式 100% 兼容。',
  importBackup: '导入数据 (.json)',
  importBackupDesc: '从原生 App 或其他浏览器还原或合并记录。',
  importPreviewTitle: '导入预览',
  importModeReplace: '完全替换现有数据',
  importModeMerge: '合并新记录',
  importReplaceDesc: '用备份文件覆盖当前的护照、签证、足迹与心愿清单。',
  importMergeDesc: '保留当前护照，仅添加 ID 不重复的新记录。',
  importSuccess: '备份导入成功！',
  exportSuccess: '已下载备份文件。',
  backupInvalidError: '无法读取备份文件，请确认为有效的 v1 JSON 备份。',
  unsupportedPassportError:
    '此备份使用的护照暂不支持网页版。网页版支持：HKG、MAC、CHN、TWN。',
  backupTooLargeError: '备份文件过大，无法导入（上限 5 MB / 5,000 条记录）。',
  pwaTipTitle: '避免数据丢失的小提示',
  pwaTipBody:
    '在 iOS Safari 上请先“添加到主屏幕”，以免系统在 7 天后清除离线数据；也建议定期导出 JSON 备份。',
  nativeAppTitle: 'iOS 与 Android 原生 App 完整体验',
  nativeAppBody:
    '网页版专注于轻量快速查询与分享。原生 App 上架后，只要导入 JSON 备份即可无缝衔接所有记录。',
  nativeAppFeatures: [
    '自定义编辑各国入境政策并随时恢复默认数据',
    '签证照片与 PDF 附件的系统级离线加密保存',
    '一键导入 Flighty CSV 飞行记录',
    '单国多次到访记录、详细日期与旅行日志',
    '与朋友离线交换旅行名片',
  ],
  disclaimerTitle: '出发前须知',
  disclaimerBody:
    '入境信息由人工维护，可能并非最新，仅供规划参考。出发前请务必向目的地政府部门及航空公司确认最新规定。',
  dataUpdated: '内置入境政策最后更新于：{date}',
  creditsTitle: '致谢与数据来源',
  creditsBody:
    '边界数据：Natural Earth 1:10m（公有领域）。底图：OpenFreeMap / CARTO。部分政策摘要整理自官方出入境机构与 Wikipedia（CC BY-SA 4.0）。',
  globeView: '3D 地球',
  flatView: '平面地图',
  goToPassportCountry: '前往护照国家',
  zoomIn: '放大',
  zoomOut: '缩小',
  continents: {
    Africa: '非洲',
    Asia: '亚洲',
    Europe: '欧洲',
    'North America': '北美洲',
    'South America': '南美洲',
    Oceania: '大洋洲',
  },
  categoryLabels: {
    visa_free: '免签',
    visa_on_arrival: '落地签',
    eta: '电子旅行授权（eTA）',
    my_visa: '我的签证',
    visa_required: '需要签证',
  },
  passportLabels: {
    HKG: '香港',
    MAC: '澳门',
    CHN: '中国',
    TWN: '台湾',
  },
  airlineLabels: {
    CX: '国泰航空',
    UO: '香港快运',
  },
  visaTypeChips: ['旅游', '申根', '多次入境', '商务', '留学'],
};

export const TRANSLATIONS: Record<ResolvedLanguage, TranslationDict> = {
  en,
  'zh-Hant': zhHant,
  'zh-Hans': zhHans,
};
