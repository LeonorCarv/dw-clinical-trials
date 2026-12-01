-- =============================================================================
-- 06_dim_country.sql
-- Country (conformed by fact_trial and fact_monthly_activity).
--
-- A trial can run in many countries. fact_trial points to a country GROUP
-- (the set of countries of the trial and the share of its sites in each);
-- bridge_country_group links each group to its countries:
--   weighted (x weight = share of sites)  -> totals are not double counted
--   unweighted                            -> trials run in each country
-- fact_monthly_activity has the country in its grain, so it uses dim_country
-- directly.
--
--   dim_country               1 row per country, plus 'Unknown' (no site)
--   bridge_country_group      country group -> country, weight = share of sites
--   clean.key_country_group   country group of each trial (used to load the facts)
--   clean.country_reference   region and income group of each country
-- =============================================================================

-- The country names below have accents (e.g. Türkiye): read the file as UTF-8.
SET client_encoding = 'UTF8';

DROP TABLE IF EXISTS dw.bridge_country_group, dw.dim_country CASCADE;
DROP TABLE IF EXISTS clean.key_country_group, clean.country_reference;

-- -----------------------------------------------------------------------------
-- Reference data: region and income group (external source).
-- -----------------------------------------------------------------------------
CREATE TABLE clean.country_reference (
    country_name text PRIMARY KEY,   -- name as in clean.trial_country
    iso3_code    char(3) NOT NULL,
    region       text NOT NULL,
    income_group text NOT NULL
);

-- Source: World Bank country classification (region and income group),
-- https://api.worldbank.org/v2/country?format=json&per_page=400, retrieved on
-- 2026-12-01. Names as in clean.trial_country; most match the World Bank name,
-- the others were matched by hand (e.g. 'South Korea' = 'Korea, Rep.',
-- 'Jersey' = 'Channel Islands'). Kosovo uses the World Bank code XKX.
INSERT INTO clean.country_reference VALUES
    ('Afghanistan',                      'AFG', 'Middle East, North Africa, Afghanistan & Pakistan',  'Low income'),
    ('Albania',                          'ALB', 'Europe & Central Asia',                              'Upper middle income'),
    ('Algeria',                          'DZA', 'Middle East, North Africa, Afghanistan & Pakistan',  'Upper middle income'),
    ('American Samoa',                   'ASM', 'East Asia & Pacific',                                'High income'),
    ('Andorra',                          'AND', 'Europe & Central Asia',                              'High income'),
    ('Angola',                           'AGO', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Antigua and Barbuda',              'ATG', 'Latin America & Caribbean',                          'High income'),
    ('Argentina',                        'ARG', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Armenia',                          'ARM', 'Europe & Central Asia',                              'Upper middle income'),
    ('Australia',                        'AUS', 'East Asia & Pacific',                                'High income'),
    ('Austria',                          'AUT', 'Europe & Central Asia',                              'High income'),
    ('Azerbaijan',                       'AZE', 'Europe & Central Asia',                              'Upper middle income'),
    ('Bahrain',                          'BHR', 'Middle East, North Africa, Afghanistan & Pakistan',  'High income'),
    ('Bangladesh',                       'BGD', 'South Asia',                                         'Lower middle income'),
    ('Barbados',                         'BRB', 'Latin America & Caribbean',                          'High income'),
    ('Belarus',                          'BLR', 'Europe & Central Asia',                              'Upper middle income'),
    ('Belgium',                          'BEL', 'Europe & Central Asia',                              'High income'),
    ('Belize',                           'BLZ', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Benin',                            'BEN', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Bhutan',                           'BTN', 'South Asia',                                         'Lower middle income'),
    ('Bolivia',                          'BOL', 'Latin America & Caribbean',                          'Lower middle income'),
    ('Bosnia and Herzegovina',           'BIH', 'Europe & Central Asia',                              'Upper middle income'),
    ('Botswana',                         'BWA', 'Sub-Saharan Africa',                                 'Upper middle income'),
    ('Brazil',                           'BRA', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Brunei',                           'BRN', 'East Asia & Pacific',                                'High income'),
    ('Bulgaria',                         'BGR', 'Europe & Central Asia',                              'High income'),
    ('Burkina Faso',                     'BFA', 'Sub-Saharan Africa',                                 'Low income'),
    ('Burundi',                          'BDI', 'Sub-Saharan Africa',                                 'Low income'),
    ('Cambodia',                         'KHM', 'East Asia & Pacific',                                'Lower middle income'),
    ('Cameroon',                         'CMR', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Canada',                           'CAN', 'North America',                                      'High income'),
    ('Cayman Islands',                   'CYM', 'Latin America & Caribbean',                          'High income'),
    ('Central African Republic',         'CAF', 'Sub-Saharan Africa',                                 'Low income'),
    ('Chad',                             'TCD', 'Sub-Saharan Africa',                                 'Low income'),
    ('Chile',                            'CHL', 'Latin America & Caribbean',                          'High income'),
    ('China',                            'CHN', 'East Asia & Pacific',                                'Upper middle income'),
    ('Colombia',                         'COL', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Comoros',                          'COM', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Costa Rica',                       'CRI', 'Latin America & Caribbean',                          'High income'),
    ('Croatia',                          'HRV', 'Europe & Central Asia',                              'High income'),
    ('Cuba',                             'CUB', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Cyprus',                           'CYP', 'Europe & Central Asia',                              'High income'),
    ('Czechia',                          'CZE', 'Europe & Central Asia',                              'High income'),
    ('Côte d''Ivoire',                   'CIV', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Democratic Republic of the Congo', 'COD', 'Sub-Saharan Africa',                                 'Low income'),
    ('Denmark',                          'DNK', 'Europe & Central Asia',                              'High income'),
    ('Dominican Republic',               'DOM', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Ecuador',                          'ECU', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Egypt',                            'EGY', 'Middle East, North Africa, Afghanistan & Pakistan',  'Lower middle income'),
    ('El Salvador',                      'SLV', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Equatorial Guinea',                'GNQ', 'Sub-Saharan Africa',                                 'Upper middle income'),
    ('Estonia',                          'EST', 'Europe & Central Asia',                              'High income'),
    ('Eswatini',                         'SWZ', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Ethiopia',                         'ETH', 'Sub-Saharan Africa',                                 'Low income'),
    ('Faroe Islands',                    'FRO', 'Europe & Central Asia',                              'High income'),
    ('Fiji',                             'FJI', 'East Asia & Pacific',                                'Upper middle income'),
    ('Finland',                          'FIN', 'Europe & Central Asia',                              'High income'),
    ('France',                           'FRA', 'Europe & Central Asia',                              'High income'),
    ('French Polynesia',                 'PYF', 'East Asia & Pacific',                                'High income'),
    ('Gabon',                            'GAB', 'Sub-Saharan Africa',                                 'Upper middle income'),
    ('Georgia',                          'GEO', 'Europe & Central Asia',                              'Upper middle income'),
    ('Germany',                          'DEU', 'Europe & Central Asia',                              'High income'),
    ('Ghana',                            'GHA', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Greece',                           'GRC', 'Europe & Central Asia',                              'High income'),
    ('Greenland',                        'GRL', 'Europe & Central Asia',                              'High income'),
    ('Grenada',                          'GRD', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Guam',                             'GUM', 'East Asia & Pacific',                                'High income'),
    ('Guatemala',                        'GTM', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Guinea',                           'GIN', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Guinea-Bissau',                    'GNB', 'Sub-Saharan Africa',                                 'Low income'),
    ('Haiti',                            'HTI', 'Latin America & Caribbean',                          'Lower middle income'),
    ('Honduras',                         'HND', 'Latin America & Caribbean',                          'Lower middle income'),
    ('Hong Kong',                        'HKG', 'East Asia & Pacific',                                'High income'),
    ('Hungary',                          'HUN', 'Europe & Central Asia',                              'High income'),
    ('Iceland',                          'ISL', 'Europe & Central Asia',                              'High income'),
    ('India',                            'IND', 'South Asia',                                         'Lower middle income'),
    ('Indonesia',                        'IDN', 'East Asia & Pacific',                                'Upper middle income'),
    ('Iran',                             'IRN', 'Middle East, North Africa, Afghanistan & Pakistan',  'Upper middle income'),
    ('Iraq',                             'IRQ', 'Middle East, North Africa, Afghanistan & Pakistan',  'Upper middle income'),
    ('Ireland',                          'IRL', 'Europe & Central Asia',                              'High income'),
    ('Israel',                           'ISR', 'Middle East, North Africa, Afghanistan & Pakistan',  'High income'),
    ('Italy',                            'ITA', 'Europe & Central Asia',                              'High income'),
    ('Jamaica',                          'JAM', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Japan',                            'JPN', 'East Asia & Pacific',                                'High income'),
    ('Jersey',                           'CHI', 'Europe & Central Asia',                              'High income'),
    ('Jordan',                           'JOR', 'Middle East, North Africa, Afghanistan & Pakistan',  'Upper middle income'),
    ('Kazakhstan',                       'KAZ', 'Europe & Central Asia',                              'Upper middle income'),
    ('Kenya',                            'KEN', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Kosovo',                           'XKX', 'Europe & Central Asia',                              'Upper middle income'),
    ('Kuwait',                           'KWT', 'Middle East, North Africa, Afghanistan & Pakistan',  'High income'),
    ('Kyrgyzstan',                       'KGZ', 'Europe & Central Asia',                              'Lower middle income'),
    ('Laos',                             'LAO', 'East Asia & Pacific',                                'Lower middle income'),
    ('Latvia',                           'LVA', 'Europe & Central Asia',                              'High income'),
    ('Lebanon',                          'LBN', 'Middle East, North Africa, Afghanistan & Pakistan',  'Lower middle income'),
    ('Lesotho',                          'LSO', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Liberia',                          'LBR', 'Sub-Saharan Africa',                                 'Low income'),
    ('Libya',                            'LBY', 'Middle East, North Africa, Afghanistan & Pakistan',  'Upper middle income'),
    ('Lithuania',                        'LTU', 'Europe & Central Asia',                              'High income'),
    ('Luxembourg',                       'LUX', 'Europe & Central Asia',                              'High income'),
    ('Macau',                            'MAC', 'East Asia & Pacific',                                'High income'),
    ('Madagascar',                       'MDG', 'Sub-Saharan Africa',                                 'Low income'),
    ('Malawi',                           'MWI', 'Sub-Saharan Africa',                                 'Low income'),
    ('Malaysia',                         'MYS', 'East Asia & Pacific',                                'Upper middle income'),
    ('Mali',                             'MLI', 'Sub-Saharan Africa',                                 'Low income'),
    ('Malta',                            'MLT', 'Middle East, North Africa, Afghanistan & Pakistan',  'High income'),
    ('Mauritius',                        'MUS', 'Sub-Saharan Africa',                                 'Upper middle income'),
    ('Mexico',                           'MEX', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Moldova',                          'MDA', 'Europe & Central Asia',                              'Upper middle income'),
    ('Monaco',                           'MCO', 'Europe & Central Asia',                              'High income'),
    ('Mongolia',                         'MNG', 'East Asia & Pacific',                                'Upper middle income'),
    ('Montenegro',                       'MNE', 'Europe & Central Asia',                              'Upper middle income'),
    ('Morocco',                          'MAR', 'Middle East, North Africa, Afghanistan & Pakistan',  'Lower middle income'),
    ('Mozambique',                       'MOZ', 'Sub-Saharan Africa',                                 'Low income'),
    ('Myanmar',                          'MMR', 'East Asia & Pacific',                                'Lower middle income'),
    ('Namibia',                          'NAM', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Nepal',                            'NPL', 'South Asia',                                         'Lower middle income'),
    ('Netherlands',                      'NLD', 'Europe & Central Asia',                              'High income'),
    ('New Caledonia',                    'NCL', 'East Asia & Pacific',                                'High income'),
    ('New Zealand',                      'NZL', 'East Asia & Pacific',                                'High income'),
    ('Nicaragua',                        'NIC', 'Latin America & Caribbean',                          'Lower middle income'),
    ('Niger',                            'NER', 'Sub-Saharan Africa',                                 'Low income'),
    ('Nigeria',                          'NGA', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('North Korea',                      'PRK', 'East Asia & Pacific',                                'Low income'),
    ('North Macedonia',                  'MKD', 'Europe & Central Asia',                              'Upper middle income'),
    ('Norway',                           'NOR', 'Europe & Central Asia',                              'High income'),
    ('Oman',                             'OMN', 'Middle East, North Africa, Afghanistan & Pakistan',  'High income'),
    ('Pakistan',                         'PAK', 'Middle East, North Africa, Afghanistan & Pakistan',  'Lower middle income'),
    ('Palestinian Territories',          'PSE', 'Middle East, North Africa, Afghanistan & Pakistan',  'Lower middle income'),
    ('Panama',                           'PAN', 'Latin America & Caribbean',                          'High income'),
    ('Papua New Guinea',                 'PNG', 'East Asia & Pacific',                                'Lower middle income'),
    ('Paraguay',                         'PRY', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Peru',                             'PER', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Philippines',                      'PHL', 'East Asia & Pacific',                                'Upper middle income'),
    ('Poland',                           'POL', 'Europe & Central Asia',                              'High income'),
    ('Portugal',                         'PRT', 'Europe & Central Asia',                              'High income'),
    ('Puerto Rico',                      'PRI', 'Latin America & Caribbean',                          'High income'),
    ('Qatar',                            'QAT', 'Middle East, North Africa, Afghanistan & Pakistan',  'High income'),
    ('Republic of the Congo',            'COG', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Romania',                          'ROU', 'Europe & Central Asia',                              'High income'),
    ('Russia',                           'RUS', 'Europe & Central Asia',                              'High income'),
    ('Rwanda',                           'RWA', 'Sub-Saharan Africa',                                 'Low income'),
    ('Saint Kitts and Nevis',            'KNA', 'Latin America & Caribbean',                          'High income'),
    ('Saint Lucia',                      'LCA', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Saudi Arabia',                     'SAU', 'Middle East, North Africa, Afghanistan & Pakistan',  'High income'),
    ('Senegal',                          'SEN', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Serbia',                           'SRB', 'Europe & Central Asia',                              'Upper middle income'),
    ('Sierra Leone',                     'SLE', 'Sub-Saharan Africa',                                 'Low income'),
    ('Singapore',                        'SGP', 'East Asia & Pacific',                                'High income'),
    ('Slovakia',                         'SVK', 'Europe & Central Asia',                              'High income'),
    ('Slovenia',                         'SVN', 'Europe & Central Asia',                              'High income'),
    ('Solomon Islands',                  'SLB', 'East Asia & Pacific',                                'Lower middle income'),
    ('Somalia',                          'SOM', 'Sub-Saharan Africa',                                 'Low income'),
    ('South Africa',                     'ZAF', 'Sub-Saharan Africa',                                 'Upper middle income'),
    ('South Korea',                      'KOR', 'East Asia & Pacific',                                'High income'),
    ('South Sudan',                      'SSD', 'Sub-Saharan Africa',                                 'Low income'),
    ('Spain',                            'ESP', 'Europe & Central Asia',                              'High income'),
    ('Sri Lanka',                        'LKA', 'South Asia',                                         'Upper middle income'),
    ('Sudan',                            'SDN', 'Sub-Saharan Africa',                                 'Low income'),
    ('Suriname',                         'SUR', 'Latin America & Caribbean',                          'Upper middle income'),
    ('Sweden',                           'SWE', 'Europe & Central Asia',                              'High income'),
    ('Switzerland',                      'CHE', 'Europe & Central Asia',                              'High income'),
    ('Syria',                            'SYR', 'Middle East, North Africa, Afghanistan & Pakistan',  'Low income'),
    ('Tajikistan',                       'TJK', 'Europe & Central Asia',                              'Lower middle income'),
    ('Tanzania',                         'TZA', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Thailand',                         'THA', 'East Asia & Pacific',                                'Upper middle income'),
    ('The Bahamas',                      'BHS', 'Latin America & Caribbean',                          'High income'),
    ('The Gambia',                       'GMB', 'Sub-Saharan Africa',                                 'Low income'),
    ('Togo',                             'TGO', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Trinidad and Tobago',              'TTO', 'Latin America & Caribbean',                          'High income'),
    ('Tunisia',                          'TUN', 'Middle East, North Africa, Afghanistan & Pakistan',  'Lower middle income'),
    ('Türkiye',                          'TUR', 'Europe & Central Asia',                              'Upper middle income'),
    ('Uganda',                           'UGA', 'Sub-Saharan Africa',                                 'Low income'),
    ('Ukraine',                          'UKR', 'Europe & Central Asia',                              'Upper middle income'),
    ('United Arab Emirates',             'ARE', 'Middle East, North Africa, Afghanistan & Pakistan',  'High income'),
    ('United Kingdom',                   'GBR', 'Europe & Central Asia',                              'High income'),
    ('United States',                    'USA', 'North America',                                      'High income'),
    ('Uruguay',                          'URY', 'Latin America & Caribbean',                          'High income'),
    ('Uzbekistan',                       'UZB', 'Europe & Central Asia',                              'Lower middle income'),
    ('Vanuatu',                          'VUT', 'East Asia & Pacific',                                'Lower middle income'),
    ('Venezuela',                        'VEN', 'Latin America & Caribbean',                          'Lower middle income'),
    ('Vietnam',                          'VNM', 'East Asia & Pacific',                                'Upper middle income'),
    ('Virgin Islands',                   'VIR', 'Latin America & Caribbean',                          'High income'),
    ('Yemen',                            'YEM', 'Middle East, North Africa, Afghanistan & Pakistan',  'Low income'),
    ('Zambia',                           'ZMB', 'Sub-Saharan Africa',                                 'Lower middle income'),
    ('Zimbabwe',                         'ZWE', 'Sub-Saharan Africa',                                 'Lower middle income');

-- Territories that the World Bank does not list on their own (added by hand).
-- The French overseas departments are part of France for the World Bank: they
-- take France's income group and the region where they are. Taiwan is listed
-- as 'Taiwan, China' (high income) in the World Bank classification table,
-- but not in the API. The others have no World Bank income group.
INSERT INTO clean.country_reference VALUES
    ('French Guiana', 'GUF', 'Latin America & Caribbean', 'High income'),
    ('Guadeloupe',    'GLP', 'Latin America & Caribbean', 'High income'),
    ('Martinique',    'MTQ', 'Latin America & Caribbean', 'High income'),
    ('Reunion',       'REU', 'Sub-Saharan Africa',        'High income'),
    ('Taiwan',        'TWN', 'East Asia & Pacific',       'High income'),
    ('Holy See',      'VAT', 'Europe & Central Asia',     'Not classified'),
    ('Montserrat',    'MSR', 'Latin America & Caribbean', 'Not classified'),
    ('Niue',          'NIU', 'East Asia & Pacific',       'Not classified');

-- -----------------------------------------------------------------------------
-- Country dimension
-- -----------------------------------------------------------------------------
CREATE TABLE dw.dim_country (
    country_key  smallint PRIMARY KEY,
    country_name text NOT NULL UNIQUE,
    iso3_code    char(3),
    region       text NOT NULL,
    income_group text NOT NULL
);

INSERT INTO dw.dim_country
SELECT row_number() OVER (ORDER BY c.country_name = 'Unknown', c.country_name),
       c.country_name,
       r.iso3_code,
       coalesce(r.region,       CASE WHEN c.country_name = 'Unknown' THEN 'Unknown' ELSE 'Not classified' END),
       coalesce(r.income_group, CASE WHEN c.country_name = 'Unknown' THEN 'Unknown' ELSE 'Not classified' END)
FROM (SELECT DISTINCT country AS country_name FROM clean.trial_country) c
LEFT JOIN clean.country_reference r USING (country_name);

-- -----------------------------------------------------------------------------
-- Country groups and bridge
-- -----------------------------------------------------------------------------
-- Two trials share a group when they have the same countries with the same
-- share of sites in each.
DROP TABLE IF EXISTS tmp_country_group;
CREATE TEMP TABLE tmp_country_group AS
SELECT tc.nct_id,
       string_agg(c.country_key || '=' || tc.site_share, ';' ORDER BY c.country_key) AS signature
FROM clean.trial_country tc
JOIN dw.dim_country c ON c.country_name = tc.country
GROUP BY tc.nct_id;

CREATE TABLE clean.key_country_group AS
SELECT t.nct_id, g.country_group_key
FROM tmp_country_group t
JOIN (SELECT signature, row_number() OVER (ORDER BY signature)::integer AS country_group_key
      FROM (SELECT DISTINCT signature FROM tmp_country_group) s) g USING (signature);

ALTER TABLE clean.key_country_group ADD PRIMARY KEY (nct_id);

CREATE TABLE dw.bridge_country_group (
    country_group_key integer,
    country_key       smallint REFERENCES dw.dim_country,
    weight            numeric NOT NULL,   -- share of the trial's sites in the country
    PRIMARY KEY (country_group_key, country_key)
);

INSERT INTO dw.bridge_country_group
SELECT DISTINCT k.country_group_key, c.country_key, tc.site_share
FROM clean.key_country_group k
JOIN clean.trial_country tc USING (nct_id)
JOIN dw.dim_country c ON c.country_name = tc.country;
