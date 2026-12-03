SET SESSION time_zone = '+00:00';

START TRANSACTION;

INSERT INTO plants (slug, name) VALUES
  ('lettuce', 'Lettuce'), ('basil', 'Basil'), ('spinach', 'Spinach'),
  ('mint', 'Mint'), ('strawberry', 'Strawberry')
ON DUPLICATE KEY UPDATE id = id;

UPDATE plants AS p
JOIN (
  SELECT 'lettuce' AS slug, 'Lactuca sativa' AS scientific_name, 'Leafy crop grown for salads.' AS description
  UNION ALL SELECT 'basil', 'Ocimum basilicum', 'Aromatic culinary herb grown for its leaves.'
  UNION ALL SELECT 'spinach', 'Spinacia oleracea', 'Cool-season leafy green.'
  UNION ALL SELECT 'mint', 'Mentha spp.', 'Aromatic herbs grown for their leaves.'
  UNION ALL SELECT 'strawberry', 'Fragaria × ananassa', 'Fruiting crop grown for its berries.'
) AS catalog ON catalog.slug = p.slug
SET p.scientific_name = COALESCE(p.scientific_name, catalog.scientific_name),
    p.description = COALESCE(p.description, catalog.description);

-- Published hydroponic pH recommendations. Preserve any existing reviewed profile.
-- TDS stays NULL until a source matching the firmware's 500 scale is reviewed.
INSERT INTO plant_requirements (plant_id, stage, ph_min, ph_max, growth_min_days, growth_max_days, source_url, validated_at)
SELECT p.id, 'general', profiles.ph_min, profiles.ph_max,
       profiles.growth_min_days, profiles.growth_max_days, profiles.source_url, UTC_TIMESTAMP(3)
FROM plants AS p
JOIN (
  SELECT 'lettuce' AS slug, 6.0 AS ph_min, 7.0 AS ph_max, 50 AS growth_min_days, 60 AS growth_max_days,
    'https://ask.ifas.ufl.edu/publication/HS1422' AS source_url
  UNION ALL SELECT 'basil', 5.5, 6.0, NULL, NULL, 'https://extension.okstate.edu/fact-sheets/electrical-conductivity-and-ph-guide-for-hydroponics'
  UNION ALL SELECT 'spinach', 6.0, 7.0, NULL, NULL, 'https://extension.okstate.edu/fact-sheets/electrical-conductivity-and-ph-guide-for-hydroponics'
  UNION ALL SELECT 'strawberry', 6.0, 6.0, NULL, NULL, 'https://extension.okstate.edu/fact-sheets/electrical-conductivity-and-ph-guide-for-hydroponics'
) AS profiles ON profiles.slug = p.slug
ON DUPLICATE KEY UPDATE plant_requirements.id = plant_requirements.id;

UPDATE plants SET image_url = 'https://commons.wikimedia.org/wiki/Special:FilePath/Lettuce_(Lactuca_sativa)_growing_in_a_pot.jpg?width=330' WHERE slug = 'lettuce' AND image_url IS NULL;
UPDATE plants SET image_url = 'https://commons.wikimedia.org/wiki/Special:FilePath/Ocimum_Basilicum.jpg?width=330' WHERE slug = 'basil' AND image_url IS NULL;
UPDATE plants SET image_url = 'https://commons.wikimedia.org/wiki/Special:FilePath/Spinach_2.jpg?width=330' WHERE slug = 'spinach' AND image_url IS NULL;
UPDATE plants SET image_url = 'https://commons.wikimedia.org/wiki/Special:FilePath/Mentha_spicata%2C_2021-07-05%2C_Beechview%2C_01.jpg?width=330' WHERE slug = 'mint' AND image_url IS NULL;
UPDATE plants SET image_url = 'https://commons.wikimedia.org/wiki/Special:FilePath/Fragaria_%C3%97_ananassa_IMG_3268.jpg?width=330' WHERE slug = 'strawberry' AND image_url IS NULL;

COMMIT;

