# Phase 5 plant management

## Activate locally

In the MySQL administrator prompt opened from the backend directory, run:

```sql
USE smart_hydroponics;
SOURCE database/migrations/004_plant_catalog.sql
GRANT DELETE ON smart_hydroponics.growing_cycle_plants TO 'your-backend-user'@'127.0.0.1';
```

Replace the example account with the backend's existing DB_USER and account host. The table grant lets the backend replace or clear an active selection without resetting the growing cycle. Restart the backend and check that /api/health reports database OK and MQTT connected.

## Verify with Postman

Sign in and keep the cookie. Get valid IDs from the catalog and your greenhouse ID from GET /api/systems.

| Method and path | Expected result |
|---|---|
| GET /api/plants | 200 with five entries in a fresh database |
| GET /api/plants/:id | 200 with plant details and any available published ranges |
| GET /api/systems/:id/plants | 200 with saved plant IDs and compatibility |
| PUT /api/systems/:id/plants | 200 with saved selections and compatibility. Send a body such as `{"plantIds":["1","2"]}` using actual IDs |
| PUT /api/systems/:id/plants with `{"plantIds":[]}` | 200 and clears the selection |

Expect 401 signed out, 404 for an inaccessible system, 403 for a viewer attempting to save, and 400 for duplicate or unknown IDs. If a write fails with DELETE denied, verify the exact table grant. If requirements are missing, verify migration 004 was applied to DB_NAME.

## Plant requirements and image credits

Published pH ranges are available for lettuce, basil, spinach, and strawberry. Lettuce also has an indicative crop duration. TDS targets remain unset until a reference on the firmware's 500 scale is validated. The API reports known conflicts and marks incomplete comparisons unknown. Selection warnings do not block saving or affect hardware controls.

- [UF/IFAS lettuce guidance](https://ask.ifas.ufl.edu/publication/HS1422)
- [Oklahoma State University Extension hydroponics guidance](https://extension.okstate.edu/fact-sheets/electrical-conductivity-and-ph-guide-for-hydroponics)

Image sources: [lettuce](https://commons.wikimedia.org/wiki/File:Lettuce_(Lactuca_sativa)_growing_in_a_pot.jpg), [basil](https://commons.wikimedia.org/wiki/File:Ocimum_Basilicum.jpg), [spinach](https://commons.wikimedia.org/wiki/File:Spinach_2.jpg), [mint](https://commons.wikimedia.org/wiki/File:Mentha_spicata,_2021-07-05,_Beechview,_01.jpg), [strawberry](https://commons.wikimedia.org/wiki/File:Fragaria_%C3%97_ananassa_IMG_3268.jpg).

Disposable MySQL HTTP checks covered every endpoint, authorization, invalid selections, persistence, concurrent writes, clearing, missing TDS, and non-overlapping synthetic TDS ranges. Synthetic values were used only by the disposable test.
