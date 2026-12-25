import type { Continent } from './types';

export const ALL_CONTINENTS: Continent[] = [
  'Africa',
  'Asia',
  'Europe',
  'North America',
  'South America',
  'Oceania',
];

const CONTINENT_GROUPS: Record<Continent, string[]> = {
  Africa: [
    'DZA', 'AGO', 'BEN', 'BWA', 'BFA', 'BDI', 'CPV', 'CMR', 'CAF', 'TCD', 'COM',
    'COG', 'COD', 'DJI', 'EGY', 'GNQ', 'ERI', 'SWZ', 'ETH', 'GAB', 'GMB', 'GHA',
    'GIN', 'GNB', 'CIV', 'KEN', 'LSO', 'LBR', 'LBY', 'MDG', 'MWI', 'MLI', 'MRT',
    'MUS', 'MAR', 'MOZ', 'MYT', 'NAM', 'NER', 'NGA', 'REU', 'RWA', 'STP', 'SEN',
    'SYC', 'SHN', 'SLE', 'SOM', 'ZAF', 'SSD', 'SDN', 'TZA', 'TGO', 'TUN', 'UGA',
    'ZMB', 'ZWE',
  ],
  Asia: [
    'AFG', 'ARM', 'AZE', 'BHR', 'BGD', 'BTN', 'BRN', 'KHM', 'CHN', 'CYP', 'GEO',
    'HKG', 'IND', 'IDN', 'IRN', 'IRQ', 'ISR', 'JPN', 'JOR', 'KAZ', 'KWT', 'KGZ',
    'LAO', 'LBN', 'MAC', 'MYS', 'MDV', 'MNG', 'MMR', 'NPL', 'PRK', 'OMN', 'PAK',
    'PSE', 'PHL', 'QAT', 'SAU', 'SGP', 'KOR', 'LKA', 'SYR', 'TWN', 'TJK', 'THA',
    'TLS', 'TUR', 'TKM', 'ARE', 'UZB', 'VNM', 'YEM',
  ],
  Europe: [
    'ALB', 'AND', 'AUT', 'BLR', 'BEL', 'BIH', 'BGR', 'HRV', 'CZE', 'DNK', 'EST',
    'FIN', 'FRA', 'FRO', 'DEU', 'GIB', 'GRC', 'HUN', 'ISL', 'IRL', 'ITA', 'XKX',
    'LVA', 'LIE', 'LTU', 'LUX', 'MLT', 'MDA', 'MCO', 'MNE', 'NLD', 'MKD', 'NOR',
    'POL', 'PRT', 'ROU', 'RUS', 'SMR', 'SRB', 'SVK', 'SVN', 'ESP', 'SWE', 'CHE',
    'UKR', 'GBR', 'VAT',
  ],
  'North America': [
    'ABW', 'AIA', 'ATG', 'BES', 'BHS', 'BLM', 'BLZ', 'BMU', 'BRB', 'CAN', 'CRI',
    'CUB', 'CUW', 'DMA', 'DOM', 'SLV', 'GLP', 'GRD', 'GRL', 'GTM', 'HTI', 'HND',
    'JAM', 'MAF', 'MEX', 'MSR', 'MTQ', 'NIC', 'PAN', 'KNA', 'LCA', 'SPM', 'SXM',
    'TCA', 'TTO', 'USA', 'VCT', 'VGB',
  ],
  'South America': [
    'ARG', 'BOL', 'BRA', 'CHL', 'COL', 'ECU', 'FLK', 'GUF', 'GUY', 'PRY', 'PER',
    'SUR', 'URY', 'VEN',
  ],
  Oceania: [
    'ATF', 'AUS', 'COK', 'FJI', 'KIR', 'MHL', 'FSM', 'MNP', 'NCL', 'NIU', 'NRU',
    'NZL', 'PLW', 'PNG', 'PYF', 'WSM', 'SLB', 'TON', 'TUV', 'VUT', 'WLF',
  ],
};

const LOOKUP: Record<string, Continent> = {};
for (const continent of ALL_CONTINENTS) {
  for (const code of CONTINENT_GROUPS[continent]) {
    LOOKUP[code] = continent;
  }
}

export function getContinentOf(iso3: string): Continent | undefined {
  return LOOKUP[iso3.toUpperCase()];
}
