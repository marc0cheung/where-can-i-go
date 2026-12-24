import type { Continent, ResolvedLanguage, VisaCategory, VisitPurpose } from '../domain/types';

export type TranslationDict = {
  appTitle: string;
  appSubtitle: string;
  loading: string;
  // Passports
  choosePassport: string;
  choosePassportSubtitle: string;
  passportHKG: string;
  passportMAC: string;
  passportCHN: string;
  passportTWN: string;
  passportShort: string;
  continue: string;
  // Tabs
  tabOverview: string;
  tabVisas: string;
  tabTravels: string;
  // Categories
  catVisaFree: string;
  catVOA: string;
  catETA: string;
  catMyVisa: string;
  catRequired: string;
  totalAccessible: string;
  entryFilter: string;
  continentFilter: string;
  visitedFilter: string;
  addPersonalVisa: string;
  issuingCountry: string;
  visaDetails: string;
  tapToEdit: string;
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
  diceFiltersLink: string;
  // Filters
  searchPlaceholder: string;
  all: string;
  been: string;
  notYet: string;
  allContinents: string;
  noMatchingCountries: string;
  clearFilters: string;
  // Country Detail
  entryRequirement: string;
  coveredByYourVisa: string;
  duration: string;
  notes: string;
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
  visaEffective: string;
  visaNotes: string;
  visaSchengenToggle: string;
  visaSchengenBadge: string;
  statusValid: string;
  statusExpiringSoon: string;
  statusExpired: string;
  statusNotYetValid: string;
  save: string;
  cancel: string;
  nativeVisaNote: string;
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
  sharePassport: string;
  markCountriesBtn: string;
  addWishlistBtn: string;
  markAsVisited: string;
  noVisitsYet: string;
  noVisitsDesc: string;
  noWishlistYet: string;
  noWishlistDesc: string;
  done: string;
  remove: string;
  pickerBeenTitle: string;
  pickerWishlistTitle: string;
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
  copyBtn: string;
  copiedToast: string;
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
  selectCountry: string;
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
  // Continents
  continents: Record<Continent, string>;
  // Purposes
  purposes: Record<VisitPurpose, string>;
  // Category helpers
  categoryLabels: Record<VisaCategory, string>;
  passportLabels: Record<string, string>;
  visaTypeChips: string[];
};

const en: TranslationDict = {
  appTitle: 'Where Can I Go?',
  appSubtitle: 'Explore visa-free access & track your world.',
  loading: 'Loading world map…',
  choosePassport: 'Select Your Passport',
  choosePassportSubtitle: 'See where you can travel visa-free in one glance. You can change this anytime.',
  passportHKG: 'Hong Kong SAR',
  passportMAC: 'Macao SAR',
  passportCHN: 'China',
  passportTWN: 'Taiwan',
  passportShort: 'Passport',
  continue: 'Explore the World',
  tabOverview: 'Overview',
  tabVisas: 'My Visas',
  tabTravels: 'Travels',
  catVisaFree: 'Visa Free',
  catVOA: 'Visa on Arrival',
  catETA: 'ETA',
  catMyVisa: 'My Visas',
  catRequired: 'Visa Required',
  totalAccessible: 'Total Accessible',
  entryFilter: 'Entry',
  continentFilter: 'Continent',
  visitedFilter: 'Visited?',
  addPersonalVisa: 'Add Personal Visa',
  issuingCountry: 'Issuing Country',
  visaDetails: 'Visa Details',
  tapToEdit: 'Tap to edit',
  savedPersonalVisas: 'Saved Personal Visas',
  allTimeTravels: 'All-Time Travels',
  countriesVisited: 'countries visited',
  countryVisited: 'country visited',
  wishlistEyebrow: 'Wishlist',
  countriesAdded: 'countries added',
  countryAdded: 'country added',
  tripsPlanned: 'trips planned',
  tripPlanned: 'trip planned',
  daysPlanned: 'Days planned',
  whereIWantToGo: 'Where I Want to Go',
  logAVisit: 'Log a Visit',
  countriesHeading: 'Countries',
  diceLongPressHint: 'Tap to roll · Long-press for filters',
  diceFiltersLink: 'Random destination filters',
  searchPlaceholder: 'Search countries…',
  all: 'All',
  been: 'Been',
  notYet: 'Not Yet',
  allContinents: 'All Continents',
  noMatchingCountries: 'No countries match your filters.',
  clearFilters: 'Clear filters',
  entryRequirement: 'Entry Requirement',
  coveredByYourVisa: 'Covered by your visa',
  duration: 'Stay',
  notes: 'Notes',
  markBeen: 'Mark Been',
  beenActive: 'Been',
  addWishlist: 'Wishlist',
  inWishlist: 'Wishlisted',
  addVisa: 'Add Visa',
  searchWeb: 'Search',
  noEntryData: 'No bundled entry rule. Verify with official authorities before travel.',
  myVisasTitle: 'My Visas',
  myVisasEmpty: 'No personal visas yet',
  myVisasEmptyDesc: 'Add a valid visa (such as Schengen, US, or Japan) to unlock those countries on your map.',
  addVisaBtn: 'Add Visa',
  editVisa: 'Edit Visa',
  deleteVisa: 'Delete',
  visaCountry: 'Issuing Country / Region',
  visaType: 'Visa Type',
  visaTypePlaceholder: 'e.g. Tourist, Multiple-entry',
  visaDuration: 'Allowed Stay (optional)',
  visaDurationPlaceholder: 'e.g. 90 days',
  visaExpiry: 'Expiry Date',
  visaEffective: 'Effective Date (optional)',
  visaNotes: 'Notes (optional)',
  visaSchengenToggle: 'Covers entire Schengen Area (29 countries)',
  visaSchengenBadge: 'Schengen Area',
  statusValid: 'Valid',
  statusExpiringSoon: 'Expiring soon',
  statusExpired: 'Expired',
  statusNotYetValid: 'Not yet valid',
  save: 'Save',
  cancel: 'Cancel',
  nativeVisaNote: 'Encrypted offline storage for visa photos & PDF attachments is coming in the iOS & Android apps.',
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
  sharePassport: 'Share Travel Passport',
  markCountriesBtn: 'Mark Countries',
  addWishlistBtn: 'Add to Wishlist',
  markAsVisited: 'Visited!',
  noVisitsYet: 'No visited countries yet',
  noVisitsDesc: 'Tap countries on the map or use Mark Countries to light up your world.',
  noWishlistYet: 'Your wishlist is empty',
  noWishlistDesc: 'Save destinations you dream of visiting next.',
  done: 'Done',
  remove: 'Remove',
  pickerBeenTitle: 'Mark Visited Countries',
  pickerWishlistTitle: 'Add to Wishlist',
  passportModalTitle: 'Travel Passport',
  layoutCard: 'Card',
  layoutStory: 'Story (9:16)',
  backdrop: 'Backdrop',
  backdropNight: 'Night',
  backdropSunset: 'Sunset',
  backdropSand: 'Sand',
  backdropBlack: 'Black',
  backdropWhite: 'White',
  showDates: 'Show Dates',
  showDays: 'Show Days',
  showHandle: 'Show @wherecanigo_app',
  shareBtn: 'Share',
  downloadBtn: 'Download PNG',
  copyBtn: 'Copy Image',
  copiedToast: 'Copied to clipboard!',
  trackedWith: 'Tracked with Where Can I Go?',
  diceRoll: 'Random Destination',
  diceFilterTitle: 'Random Destination Filters',
  diceContinents: 'Continents',
  diceAirlines: 'Airlines',
  diceIncludeAll: 'Include All Entry Requirements',
  diceIncludeAllDesc: 'Include ETA and visa-required countries in the draw.',
  diceEligibleCount: '{count} eligible destinations',
  diceEmptyError: 'No destinations match the current filters.',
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
  selectCountry: 'Select Country',
  settingsTitle: 'Settings',
  languageLabel: 'Language',
  languageAuto: 'Auto',
  themeLabel: 'Appearance',
  themeSystem: 'System',
  themeLight: 'Light',
  themeDark: 'Dark',
  searchEngineLabel: 'Web Search Engine',
  backupSection: 'Backup & Transfer',
  exportBackup: 'Export Backup (.json)',
  exportBackupDesc: '100% compatible with iOS & Android v1 backup format.',
  importBackup: 'Import Backup (.json)',
  importBackupDesc: 'Restore or merge records from the native app or another browser.',
  importPreviewTitle: 'Import Preview',
  importModeReplace: 'Replace Everything',
  importModeMerge: 'Merge New Records',
  importReplaceDesc: 'Overwrites current passport, visas, visits and wishlist with this file.',
  importMergeDesc: 'Keeps current passport and adds only records with new IDs.',
  importSuccess: 'Backup imported successfully!',
  exportSuccess: 'Backup file downloaded.',
  backupInvalidError: 'Could not read backup file. Make sure it is a valid v1 JSON backup.',
  pwaTipTitle: 'Keep Your Records Safe',
  pwaTipBody: 'Add this site to your Home Screen to prevent Safari from clearing offline data after 7 days, and export a JSON backup regularly.',
  nativeAppTitle: 'Full Experience on iOS & Android',
  nativeAppBody: 'This web edition stays fast and lightweight for quick lookup. Download the native app when released and transfer your JSON backup seamlessly.',
  nativeAppFeatures: [
    'Encrypted offline visa photo & PDF attachments',
    'One-tap Flighty CSV flight log import',
    'Detailed multi-trip history, dates & travel journal',
    'Offline travel card swapping with friends',
  ],
  disclaimerTitle: 'Important Disclaimer',
  disclaimerBody: 'Entry policies are maintained manually and may be outdated. Always confirm current rules with official authorities and your airline before traveling.',
  dataUpdated: 'Policy snapshot: {date}',
  creditsTitle: 'Data & Credits',
  creditsBody: 'Borders: Natural Earth 1:10m (Public Domain). Base map: OpenFreeMap / CARTO. Some policy summaries adapted from official immigration sources and Wikipedia (CC BY-SA 4.0).',
  globeView: '3D Globe',
  flatView: 'Flat Map',
  continents: {
    Africa: 'Africa',
    Asia: 'Asia',
    Europe: 'Europe',
    'North America': 'North America',
    'South America': 'South America',
    Oceania: 'Oceania',
  },
  purposes: {
    leisure: 'Leisure',
    business: 'Business',
    family: 'Family',
    transit: 'Transit',
    study: 'Study',
    other: 'Other',
  },
  categoryLabels: {
    visa_free: 'Visa Free',
    visa_on_arrival: 'Visa on Arrival',
    eta: 'ETA',
    my_visa: 'My Visa',
    visa_required: 'Visa Required',
  },
  passportLabels: {
    HKG: 'Hong Kong SAR',
    MAC: 'Macao SAR',
    CHN: 'China',
    TWN: 'Taiwan',
  },
  visaTypeChips: ['Tourist', 'Schengen', 'Multiple-entry', 'Business', 'Student'],
};

const zhHant: TranslationDict = {
  appTitle: '跟住去邊度',
  appSubtitle: '一眼睇清護照免簽國家，點亮你嘅世界地圖。',
  loading: '正在載入世界地圖…',
  choosePassport: '選擇你的護照',
  choosePassportSubtitle: '立即查看可免簽前往的國家與地區，之後可隨時切換。',
  passportHKG: '香港特別行政區',
  passportMAC: '澳門特別行政區',
  passportCHN: '中國',
  passportTWN: '台灣',
  passportShort: '護照',
  continue: '開始探索世界',
  tabOverview: '總覽',
  tabVisas: '我的簽證',
  tabTravels: '旅程',
  catVisaFree: '免簽',
  catVOA: '落地簽',
  catETA: '電子授權',
  catMyVisa: '我的簽證',
  catRequired: '需要簽證',
  totalAccessible: '可前往總數',
  entryFilter: '入境',
  continentFilter: '大洲',
  visitedFilter: '去過？',
  addPersonalVisa: '新增個人簽證',
  issuingCountry: '簽發國家',
  visaDetails: '簽證詳情',
  tapToEdit: '點擊編輯',
  savedPersonalVisas: '已儲存的個人簽證',
  allTimeTravels: '累計旅程',
  countriesVisited: '個國家／地區',
  countryVisited: '個國家／地區',
  wishlistEyebrow: '想去清單',
  countriesAdded: '個國家已加入',
  countryAdded: '個國家已加入',
  tripsPlanned: '趟計劃旅程',
  tripPlanned: '趟計劃旅程',
  daysPlanned: '預計天數',
  whereIWantToGo: '我想去的地方',
  logAVisit: '記錄旅程',
  countriesHeading: '國家／地區',
  diceLongPressHint: '點擊抽籤 · 長按篩選',
  diceFiltersLink: '隨機目的地篩選',
  searchPlaceholder: '搜尋國家或地區…',
  all: '全部',
  been: '去過',
  notYet: '未去過',
  allContinents: '全部大洲',
  noMatchingCountries: '沒有符合條件的國家或地區。',
  clearFilters: '清除篩選',
  entryRequirement: '入境要求',
  coveredByYourVisa: '已由你的個人簽證覆蓋',
  duration: '停留期限',
  notes: '備註',
  markBeen: '標記去過',
  beenActive: '已去過',
  addWishlist: '加入想去',
  inWishlist: '已加入想去',
  addVisa: '新增簽證',
  searchWeb: '搜尋',
  noEntryData: '暫無內建入境規則，出發前請向官方機構確認最新規定。',
  myVisasTitle: '我的簽證',
  myVisasEmpty: '尚未新增個人簽證',
  myVisasEmptyDesc: '加入有效簽證（例如申根、美簽或日簽），即可在地圖上即時解鎖對應國家。',
  addVisaBtn: '新增簽證',
  editVisa: '編輯簽證',
  deleteVisa: '刪除',
  visaCountry: '簽發國家／地區',
  visaType: '簽證類型',
  visaTypePlaceholder: '例如：旅遊簽證、多次入境',
  visaDuration: '停留期限（選填）',
  visaDurationPlaceholder: '例如：90 天',
  visaExpiry: '到期日',
  visaEffective: '生效日（選填）',
  visaNotes: '備註（選填）',
  visaSchengenToggle: '覆蓋整個申根區（29 個國家）',
  visaSchengenBadge: '申根區',
  statusValid: '有效',
  statusExpiringSoon: '即將到期',
  statusExpired: '已過期',
  statusNotYetValid: '尚未生效',
  save: '儲存',
  cancel: '取消',
  nativeVisaNote: '簽證照片與 PDF 附件的系統級離線加密保存，將於 iOS 及 Android 原生 App 提供。',
  travelsBeen: '已去過',
  travelsWishlist: '想去清單',
  whereIveBeen: '我去過的地方',
  countriesLabel: '個國家',
  countryLabel: '個國家',
  tripsLabel: '趟旅程',
  tripLabel: '趟旅程',
  continentsLabel: '個大洲',
  continentLabel: '個大洲',
  daysLabel: '天',
  close: '關閉',
  firstTrip: '首次旅程',
  latestTrip: '最近旅程',
  sharePassport: '分享旅行護照圖',
  markCountriesBtn: '批次標記國家',
  addWishlistBtn: '新增想去地點',
  markAsVisited: '已去過！',
  noVisitsYet: '尚未標記去過的國家',
  noVisitsDesc: '點擊地圖上的國家，或使用「批次標記國家」點亮你的世界。',
  noWishlistYet: '想去清單還是空的',
  noWishlistDesc: '收藏下一個夢想目的地。',
  done: '完成',
  remove: '移除',
  pickerBeenTitle: '標記去過的國家',
  pickerWishlistTitle: '新增想去清單',
  passportModalTitle: '旅行護照',
  layoutCard: '卡片',
  layoutStory: '限時動態 (9:16)',
  backdrop: '背景',
  backdropNight: '夜空',
  backdropSunset: '日落',
  backdropSand: '沙色',
  backdropBlack: '純黑',
  backdropWhite: '純白',
  showDates: '顯示日期',
  showDays: '顯示天數',
  showHandle: '顯示 @wherecanigo_app',
  shareBtn: '分享',
  downloadBtn: '下載 PNG',
  copyBtn: '複製圖片',
  copiedToast: '已複製到剪貼簿！',
  trackedWith: '使用 跟住去邊度 記錄',
  diceRoll: '隨機目的地',
  diceFilterTitle: '隨機抽籤篩選',
  diceContinents: '大洲',
  diceAirlines: '航空公司',
  diceIncludeAll: '包含所有入境類型',
  diceIncludeAllDesc: '將電子授權（ETA）與需要簽證的國家也納入抽籤。',
  diceEligibleCount: '共有 {count} 個符合條件的目的地',
  diceEmptyError: '目前篩選條件下沒有符合的目的地。',
  reset: '重置',
  passportLabel: '護照',
  activeVisa: '張有效簽證',
  activeVisas: '張有效簽證',
  countryCovered: '個覆蓋國家',
  countriesCovered: '個覆蓋國家',
  expiringSoonLabel: '即將到期',
  totalVisasLabel: '總簽證數',
  statusActive: '有效',
  statusExpiring: '即將到期',
  statusUpcoming: '尚未生效',
  moveToBeen: '移至去過',
  visitedBefore: '曾經去過',
  selectCountry: '選擇國家或地區',
  settingsTitle: '設定',
  languageLabel: '語言',
  languageAuto: '跟隨系統',
  themeLabel: '外觀',
  themeSystem: '跟隨系統',
  themeLight: '淺色',
  themeDark: '深色',
  searchEngineLabel: '網頁搜尋引擎',
  backupSection: '備份與資料轉移',
  exportBackup: '匯出備份 (.json)',
  exportBackupDesc: '與 iOS / Android v1 備份格式 100% 相容。',
  importBackup: '匯入備份 (.json)',
  importBackupDesc: '從原生 App 或其他瀏覽器還原或合併紀錄。',
  importPreviewTitle: '匯入預覽',
  importModeReplace: '完全取代現有資料',
  importModeMerge: '合併新紀錄',
  importReplaceDesc: '以備份檔覆蓋目前的護照、簽證、已去過與想去清單。',
  importMergeDesc: '保留目前護照，僅加入 ID 不重複的新紀錄。',
  importSuccess: '備份匯入成功！',
  exportSuccess: '已下載備份檔案。',
  backupInvalidError: '無法讀取備份檔，請確認為有效的 v1 JSON 備份。',
  pwaTipTitle: '避免資料遺失的小提示',
  pwaTipBody: '在 iOS Safari 上請先「加入主畫面」，以免系統在 7 天後清除離線資料；亦建議定期匯出 JSON 備份。',
  nativeAppTitle: 'iOS 與 Android 原生 App 完整體驗',
  nativeAppBody: '網頁版專注於輕量快速查詢與分享。原生 App 上架後，只要匯入 JSON 備份即可無痛接續所有紀錄。',
  nativeAppFeatures: [
    '簽證照片與 PDF 附件的離線加密保存',
    '一鍵匯入 Flighty CSV 飛行紀錄',
    '單國多次行程、詳細日期與旅行日誌',
    '與朋友離線交換旅行名片',
  ],
  disclaimerTitle: '重要免責聲明',
  disclaimerBody: '入境政策由人工整理，可能隨時間變動。出發前請務必向目的地官方機構及航空公司確認最新規定。',
  dataUpdated: '政策快照日期：{date}',
  creditsTitle: '資料來源與致謝',
  creditsBody: '邊界資料：Natural Earth 1:10m（公有領域）。底圖：OpenFreeMap / CARTO。部分政策摘要整理自官方出入境機構與 Wikipedia（CC BY-SA 4.0）。',
  globeView: '3D 地球',
  flatView: '平面地圖',
  continents: {
    Africa: '非洲',
    Asia: '亞洲',
    Europe: '歐洲',
    'North America': '北美洲',
    'South America': '南美洲',
    Oceania: '大洋洲',
  },
  purposes: {
    leisure: '旅遊',
    business: '商務',
    family: '探親',
    transit: '轉機',
    study: '留學',
    other: '其他',
  },
  categoryLabels: {
    visa_free: '免簽',
    visa_on_arrival: '落地簽',
    eta: '電子授權',
    my_visa: '個人簽證',
    visa_required: '需要簽證',
  },
  passportLabels: {
    HKG: '香港特別行政區',
    MAC: '澳門特別行政區',
    CHN: '中國',
    TWN: '台灣',
  },
  visaTypeChips: ['旅遊', '申根', '多次入境', '商務', '留學'],
};

const zhHans: TranslationDict = {
  appTitle: '跟着去哪儿',
  appSubtitle: '一眼看清护照免签国家，点亮你的世界地图。',
  loading: '正在加载世界地图…',
  choosePassport: '选择你的护照',
  choosePassportSubtitle: '立即查看可免签前往的国家与地区，之后可随时切换。',
  passportHKG: '香港特别行政区',
  passportMAC: '澳门特别行政区',
  passportCHN: '中国',
  passportTWN: '台湾',
  passportShort: '护照',
  continue: '开始探索世界',
  tabOverview: '总览',
  tabVisas: '我的签证',
  tabTravels: '旅程',
  catVisaFree: '免签',
  catVOA: '落地签',
  catETA: '电子授权',
  catMyVisa: '我的签证',
  catRequired: '需要签证',
  totalAccessible: '可前往总数',
  entryFilter: '入境',
  continentFilter: '大洲',
  visitedFilter: '去过？',
  addPersonalVisa: '添加个人签证',
  issuingCountry: '签发国家',
  visaDetails: '签证详情',
  tapToEdit: '点击编辑',
  savedPersonalVisas: '已保存的个人签证',
  allTimeTravels: '累计旅程',
  countriesVisited: '个国家／地区',
  countryVisited: '个国家／地区',
  wishlistEyebrow: '想去清单',
  countriesAdded: '个国家已加入',
  countryAdded: '个国家已加入',
  tripsPlanned: '趟计划旅程',
  tripPlanned: '趟计划旅程',
  daysPlanned: '预计天数',
  whereIWantToGo: '我想去的地方',
  logAVisit: '记录旅程',
  countriesHeading: '国家／地区',
  diceLongPressHint: '点击抽签 · 长按筛选',
  diceFiltersLink: '随机目的地筛选',
  searchPlaceholder: '搜索国家或地区…',
  all: '全部',
  been: '去过',
  notYet: '未去过',
  allContinents: '全部大洲',
  noMatchingCountries: '没有符合条件的国家或地区。',
  clearFilters: '清除筛选',
  entryRequirement: '入境要求',
  coveredByYourVisa: '已由你的个人签证覆盖',
  duration: '停留期限',
  notes: '备注',
  markBeen: '标记去过',
  beenActive: '已去过',
  addWishlist: '加入想去',
  inWishlist: '已加入想去',
  addVisa: '添加签证',
  searchWeb: '搜索',
  noEntryData: '暂无内置入境规则，出发前请向官方机构确认最新规定。',
  myVisasTitle: '我的签证',
  myVisasEmpty: '尚未添加个人签证',
  myVisasEmptyDesc: '添加有效签证（例如申根、美签或日签），即可在地图上即时解锁对应国家。',
  addVisaBtn: '添加签证',
  editVisa: '编辑签证',
  deleteVisa: '删除',
  visaCountry: '签发国家／地区',
  visaType: '签证类型',
  visaTypePlaceholder: '例如：旅游签证、多次入境',
  visaDuration: '停留期限（选填）',
  visaDurationPlaceholder: '例如：90 天',
  visaExpiry: '到期日',
  visaEffective: '生效日（选填）',
  visaNotes: '备注（选填）',
  visaSchengenToggle: '覆盖整个申根区（29 个国家）',
  visaSchengenBadge: '申根区',
  statusValid: '有效',
  statusExpiringSoon: '即将到期',
  statusExpired: '已过期',
  statusNotYetValid: '尚未生效',
  save: '保存',
  cancel: '取消',
  nativeVisaNote: '签证照片与 PDF 附件的系统级离线加密保存，将于 iOS 及 Android 原生 App 提供。',
  travelsBeen: '已去过',
  travelsWishlist: '想去清单',
  whereIveBeen: '我去过的地方',
  countriesLabel: '个国家',
  countryLabel: '个国家',
  tripsLabel: '趟旅程',
  tripLabel: '趟旅程',
  continentsLabel: '个大洲',
  continentLabel: '个大洲',
  daysLabel: '天',
  close: '关闭',
  firstTrip: '首次旅程',
  latestTrip: '最近旅程',
  sharePassport: '分享旅行护照图',
  markCountriesBtn: '批量标记国家',
  addWishlistBtn: '添加想去地点',
  markAsVisited: '已去过！',
  noVisitsYet: '尚未标记去过的国家',
  noVisitsDesc: '点击地图上的国家，或使用“批量标记国家”点亮你的世界。',
  noWishlistYet: '想去清单还是空的',
  noWishlistDesc: '收藏下一个梦想目的地。',
  done: '完成',
  remove: '移除',
  pickerBeenTitle: '标记去过的国家',
  pickerWishlistTitle: '添加想去清单',
  passportModalTitle: '旅行护照',
  layoutCard: '卡片',
  layoutStory: '快拍 (9:16)',
  backdrop: '背景',
  backdropNight: '夜空',
  backdropSunset: '日落',
  backdropSand: '沙色',
  backdropBlack: '纯黑',
  backdropWhite: '纯白',
  showDates: '显示日期',
  showDays: '显示天数',
  showHandle: '显示 @wherecanigo_app',
  shareBtn: '分享',
  downloadBtn: '下载 PNG',
  copyBtn: '复制图片',
  copiedToast: '已复制到剪贴板！',
  trackedWith: '使用 Where Can I Go? 记录',
  diceRoll: '随机目的地',
  diceFilterTitle: '随机抽签筛选',
  diceContinents: '大洲',
  diceAirlines: '航空公司',
  diceIncludeAll: '包含所有入境类型',
  diceIncludeAllDesc: '将电子授权（ETA）与需要签证的国家也纳入抽签。',
  diceEligibleCount: '共有 {count} 个符合条件的目的地',
  diceEmptyError: '当前筛选条件下没有符合的目的地。',
  reset: '重置',
  passportLabel: '护照',
  activeVisa: '张有效签证',
  activeVisas: '张有效签证',
  countryCovered: '个覆盖国家',
  countriesCovered: '个覆盖国家',
  expiringSoonLabel: '即将到期',
  totalVisasLabel: '总签证数',
  statusActive: '有效',
  statusExpiring: '即将到期',
  statusUpcoming: '尚未生效',
  moveToBeen: '移至去过',
  visitedBefore: '曾经去过',
  selectCountry: '选择国家或地区',
  settingsTitle: '设置',
  languageLabel: '语言',
  languageAuto: '跟随系统',
  themeLabel: '外观',
  themeSystem: '跟随系统',
  themeLight: '浅色',
  themeDark: '深色',
  searchEngineLabel: '网页搜索引擎',
  backupSection: '备份与数据转移',
  exportBackup: '导出备份 (.json)',
  exportBackupDesc: '与 iOS / Android v1 备份格式 100% 兼容。',
  importBackup: '导入备份 (.json)',
  importBackupDesc: '从原生 App 或其他浏览器还原或合并记录。',
  importPreviewTitle: '导入预览',
  importModeReplace: '完全替换现有数据',
  importModeMerge: '合并新记录',
  importReplaceDesc: '用备份文件覆盖当前的护照、签证、已去过与想去清单。',
  importMergeDesc: '保留当前护照，仅添加 ID 不重复的新记录。',
  importSuccess: '备份导入成功！',
  exportSuccess: '已下载备份文件。',
  backupInvalidError: '无法读取备份文件，请确认为有效的 v1 JSON 备份。',
  pwaTipTitle: '避免数据丢失的小提示',
  pwaTipBody: '在 iOS Safari 上请先“添加到主屏幕”，以免系统在 7 天后清除离线数据；也建议定期导出 JSON 备份。',
  nativeAppTitle: 'iOS 与 Android 原生 App 完整体验',
  nativeAppBody: '网页版专注于轻量快速查询与分享。原生 App 上架后，只要导入 JSON 备份即可无缝衔接所有记录。',
  nativeAppFeatures: [
    '签证照片与 PDF 附件的离线加密保存',
    '一键导入 Flighty CSV 飞行记录',
    '单国多次行程、详细日期与旅行日志',
    '与朋友离线交换旅行名片',
  ],
  disclaimerTitle: '重要免责声明',
  disclaimerBody: '入境政策由人工整理，可能随时间变动。出发前请务必向目的地官方机构及航空公司确认最新规定。',
  dataUpdated: '政策快照日期：{date}',
  creditsTitle: '数据来源与致谢',
  creditsBody: '边界数据：Natural Earth 1:10m（公有领域）。底图：OpenFreeMap / CARTO。部分政策摘要整理自官方出入境机构与 Wikipedia（CC BY-SA 4.0）。',
  globeView: '3D 地球',
  flatView: '平面地图',
  continents: {
    Africa: '非洲',
    Asia: '亚洲',
    Europe: '欧洲',
    'North America': '北美洲',
    'South America': '南美洲',
    Oceania: '大洋洲',
  },
  purposes: {
    leisure: '旅游',
    business: '商务',
    family: '探亲',
    transit: '中转',
    study: '留学',
    other: '其他',
  },
  categoryLabels: {
    visa_free: '免签',
    visa_on_arrival: '落地签',
    eta: '电子授权',
    my_visa: '个人签证',
    visa_required: '需要签证',
  },
  passportLabels: {
    HKG: '香港特别行政区',
    MAC: '澳门特别行政区',
    CHN: '中国',
    TWN: '台湾',
  },
  visaTypeChips: ['旅游', '申根', '多次入境', '商务', '留学'],
};

export const TRANSLATIONS: Record<ResolvedLanguage, TranslationDict> = {
  en,
  'zh-Hant': zhHant,
  'zh-Hans': zhHans,
};
