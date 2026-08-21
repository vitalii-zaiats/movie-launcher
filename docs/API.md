# kinostrain.com — API (витягнуто з .har)

**Base URL:** `https://api.kinostrain.com/api`
**Авторизація:** відсутня. Жоден запит не має `Authorization`/cookie — публічний API.
**CORS:** `access-control-allow-origin: https://kinostrain.com` (потрібен заголовок `Origin: https://kinostrain.com`, інакше браузер заблокує; з curl/сервера — без різниці).
**Кеш:** `cache-control: max-age=300, public, s-maxage=300, stale-while-revalidate=600` (Cloudflare).

Спільні параметри:
- `type` — `movie` | `serial` | `cartoon-movie` | `cartoon-series` | `anime`. Без параметра — все разом.
- `page` — номер сторінки (пагінація в `meta`).

---

## 1. GET /api/catalog

Список контенту з пагінацією.

```
GET /api/catalog?type=movie&page=1
GET /api/catalog?type=serial&genres=vijna-i-politika
GET /api/catalog?type=serial&year=2024
GET /api/catalog?type=serial&year=2006-2010
GET /api/catalog                       # без фільтрів — усі типи
```

Параметри: `type`, `page`, `genres` (slug), `year` (рік або діапазон-slug з /catalog/filters).

Відповідь:
```json
{
  "data": [{
    "name": "str", "originalName": "str", "slug": "str",
    "type": "movie", "format": "film",
    "imdbMark": 7.4, "posterUrl": "str",
    "yearStart": 2024, "yearEnd": null,
    "genres": [{"name": "str", "slug": "str"}],
    "seasonsCount": 1, "lastUpdatePage": "str",
    "firstReadySeason": {"number": 1, "lastReadyEpisode": null, "readyEpisodesCount": 0, "lastUrlSuffix": null},
    "lastReadySeason":  {"number": 1, "lastReadyEpisode": null, "readyEpisodesCount": 0, "lastUrlSuffix": null}
  }],
  "meta": {"page": 1, "perPage": 20, "total": 3436, "totalPages": 172}
}
```

## 2. GET /api/catalog/filters

Довідник фільтрів для всіх типів контенту (без параметрів).

```json
{
  "movie":          {"genres": {"popular": [{"name","slug"}], "other": [...]},
                     "years":  [{"name": "2026", "slug": "2026"}],
                     "totalCount": 3436},
  "serial": {...}, "cartoon-movie": {...}, "cartoon-series": {...}, "anime": {...}
}
```
Slug-и років: `2026, 2025, 2024, 2023, 2022, 2021, 2021-2026, 2016-2020, 2011-2015, 2006-2010, 2001-2005, 2000-1900`.
Популярні жанри: `bojovik, drama, komedia, triler, zahi, fantastika-ta-fentezi, kriminal, detektiv, prigodi, eksn, melodrama` (+ ~31 в `other`).

## 3. GET /api/trending

Тренди. Параметр: `type` (опційно).
```
GET /api/trending?type=movie
```
Відповідь: `{"data": [...]}` — картка як у каталозі **плюс** `sliderPosterUrl`, `sliderUrl`, `shortDescription`, `time`, `country`. Пагінації немає.

## 4. GET /api/slider

Головний слайдер. Параметр: `type` (опційно).
```
GET /api/slider?type=serial
```
Відповідь: `{"data": [...]}` — картка + `sliderPosterUrl`, `sliderUrl`, `shortDescription`, `ageRestrictions`, `time`, `country`, `trailerYoutubeId`.

## 5. GET /api/persons

Актори/режисери, з пагінацією (`meta` як у каталозі).
```json
{"data": [{"name","originalName","slug","posterUrl","gender": 1|2,
           "careerRoles": ["str"]}],
 "meta": {"page","perPage","total","totalPages"}}
```

## 6. GET /api/content/{slug}

Повна сторінка тайтлу.
```
GET /api/content/zlovisni-merci-u-vogni
GET /api/content/grifini-sim-anin?season=18
```

Параметр: `season` (опційно).

> **Сезони довантажуються.** Серіал повертає **всі** свої сезони, але наповнює
> епізодами й плеєрами рівно **один**. Решта приходять із `players: null`,
> `episodes: null` і порожнім `playerData`. Щоб наповнити інший — `?season=N`.
> Порожній сезон означає «ще не завантажений», а не «немає що дивитись».
```json
{"data": {
  "id": 458, "name", "originalName", "slug", "type", "format",
  "imdbMark": 6.4, "ratingsCount": 1, "averageRating": 8, "commentsCount": 0,
  "posterUrl", "sliderUrl", "yearStart", "yearEnd",
  "genres": [{"name","slug"}],
  "ageRestrictions": 18, "shortDescription", "time": "1 год 50 хв", "country",
  "seasons": [{
    "id", "number", "description", "shortDescription", "releaseDate",
    "posterUrl", "trailerYoutubeId",
    "frames": [{"url", "source": "backdrop", "episodeNumber": null, "position": 0}],
    "playerData": <дві форми, див. нижче>,
    "players": ["ashdi", "tortuga", "vidsrc"],
    "rightsBlocked": false,
    "lastReadyEpisode", "readyEpisodesCount", "urlSuffixes", "lastUrlSuffix",
    "episodes": [{"number": 1, "name": "Пілотний епізод",
                  "airDate": "2020-04-15", "ready": true}]   // null у фільма
  }],
  "cast":      [{"name","originalName","slug","character","posterUrl","gender"}],
  "directors": [{"name","originalName","slug","character": null,"posterUrl","gender"}],
  "trailerYoutubeId",
  "franchise": null | {"name","slug","description",
                       "items": [{"name","originalName","slug","format","year","imdbMark",
                                  "posterUrl","seasonNumber","lastUrlSuffix","isCurrent"}]}
}}
```

### Дві форми `playerData`

**Фільм** — ключі це провайдери:
```json
{"ashdi": [{"name": "DniproFilm", "link": "https://ashdi.vip/vod/276636"}],
 "vidsrc": [{"name": "Оригінал", "link": "https://vsembed.su/embed/movie?imdb=tt24326462"}]}
```

**Серіал** — ключі це **номери епізодів**, провайдери на рівень глибше:
```json
{"1": {"ashdi":  [{"name": "Le-Doyen", "link": "https://ashdi.vip/vod/140685"},
                  {"name": "DniproFilm", "link": "https://ashdi.vip/vod/89983"}],
       "vidsrc": [{"name": "Оригінал", "link": "https://vsembed.su/embed/tv?imdb=tt0182576&season=18&episode=1"}]},
 "2": {...}}
```

Провайдер зі списку `players` може не мати жодного джерела в `playerData` —
`players` це те, що сайт готовий показати, а не те, що реально грає.

## 7. GET /api/content/{id}/comments

Коментарі за **числовим id** (не slug), з пагінацією.
```
GET /api/content/458/comments?page=1
→ {"data": [], "meta": {"page": 1, "perPage": 10, "totalPages": 0, "total": 0}}
```

## 8. POST /api/content/cards

Батч-запит карток за списком slug-ів (є CORS-preflight `OPTIONS`).
```
POST /api/content/cards
Content-Type: application/json

{"slugs": ["lihtari", "grifini-sim-anin"]}
```
Відповідь: `{"data": [...]}` — картка + `averageRating`, `ratingsCount`, `time`.

## 9. GET /api/search

Пошук за назвою. **Не було в захопленому трафіку** — знайдено пізніше, перевірено на живому API.

```
GET /api/search?q=мерц
GET /api/search?q=cs&limit=10
```

Параметри: `q` (обовʼязковий), `limit` (опційно; типово 10).
Пагінації немає, `meta` немає — що прийшло, те й усе. Запит коротший за дві літери повертає порожній `data`.

```json
{"data": [{
  "name": "Дріт мерця", "originalName": "Dead Man's Wire", "slug": "drit-merca",
  "type": "movie", "format": "film", "imdbMark": 6.4,
  "posterUrl": "str", "yearStart": 2026, "yearEnd": null,
  "firstReadySeason": {"number": 1, "lastReadyEpisode": null, "readyEpisodesCount": 0, "lastUrlSuffix": null},
  "highlight": {"name": "Дріт <mark>мерця</mark>"}
}]}
```

Картка тонша за каталожну: **немає** `genres`, `seasonsCount`, `lastReadySeason`.
`highlight` є не завжди — покладатись на нього не можна.

---

## Сторонні хости в .har (не частина API)
- `https://ashdi.vip/player/vod-mod/stats_collect.php` — телеметрія плеєра ashdi.
- Медіа/постери віддаються з `https://api.kinostrain.com/uploads/...` (`.webp`).

## Приклад curl
```bash
curl -s 'https://api.kinostrain.com/api/catalog?type=movie&page=1' \
  -H 'Origin: https://kinostrain.com' -H 'Referer: https://kinostrain.com/' | jq

curl -s 'https://api.kinostrain.com/api/content/cards' \
  -H 'Content-Type: application/json' -H 'Origin: https://kinostrain.com' \
  -d '{"slugs":["lihtari","grifini-sim-anin"]}' | jq
```
