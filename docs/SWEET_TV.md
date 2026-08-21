# sweet.tv — безкоштовне ТБ (витягнуто з .har)

Захоплення: `docs/har/sweet.tv_Archive [26-08-21 11-11-20].har`. Кожен запит нижче
перевірено на живому API 21 серпня 2026 з новим UUID — усі відповідають.

**Три різні хости, три різні ролі:**

| Хост | Що дає | Заголовки |
|---|---|---|
| `sweet.tv/webapi/...` | каталог каналів, сторінка каналу | `x-device: web` |
| `api.sweet.tv/TvService/...` | відкриття та закриття потоку | `x-device`, `x-device-id` |
| `static.sweet.tv/tv/epg/...` | програма передач | немає |

**Авторизація:** для безкоштовних каналів немає. Жоден із запитів не несе
`Authorization` чи cookie — достатньо UUID, який клієнт вигадує собі сам.
Канали з `available_without_auth: false` цим шляхом не відкриються.

**`x-device`** на `api.sweet.tv` — це не рядок, а п'ять чисел через `;`:
`versionCode;deviceType;deviceSubType;applicationType;versionString`. Веб-плеєр
шле `1;22;39;2;9.0.24`, де 22 = `DT_Web_Browser`, 39 = `DST_MACOS`,
2 = `AT_SWEET_TV_Player`. Значення для Android TV у захопленні немає.

**`et.sweet.tv/AnalyticsService/*`** — телеметрія плеєра
(`GetAccessToken`, `TvPlayerEvent`). Потік відкривається і грає без жодного з
цих викликів; перевірено.

---

## 1. GET /webapi/v2/public/ua-uk/free-tv/channel_list

Усі безкоштовні канали одним запитом. 139 штук, ~139 КБ.

```
GET https://sweet.tv/webapi/v2/public/ua-uk/free-tv/channel_list
x-device: web
```

Відповідь:
```json
{
  "channels": [{
    "id": 3554,
    "slug": "3554-zradniki-hd",
    "route": "free_channel",
    "name": "SWEET.TV Originals HD",
    "banner_url": "http://static.sweet.tv/images/cache/v2/channel_banner/COIb/3554-zradniki-hd.png",
    "icon_small_url": "str",
    "icon_v2_url": "str",
    "original_banner_url": "str",
    "original_icon_small_url": "str",
    "original_icon_v2_url": "str",
    "colour": "#23D3DC",
    "available_without_auth": true,
    "is_fast_channel": true,
    "catchup": true,
    "catchup_duration": 7,
    "category": [27, 29, 30, 36, 1000],
    "custom_seo": {"title": null, "page_title": null},
    "epg_now": "Відкривай український край - Львів"
  }],
  "categories": [{
    "id": 29, "slug": "rozvazhalni-uk", "title": "Розважальні",
    "caption": "Розважальні", "order": 9,
    "poster_url": "str", "route": "free_category",
    "translations": [{"locale": "uk", "slug": "rozvazhalni-uk"}]
  }]
}
```

- `id` — те, що йде в `OpenStream`. `slug` — тільки для URL сторінки.
- `category` — список id, канал належить кільком. `1000` = «Всi», псевдокатегорія.
- `epg_now` — назва передачі, що йде зараз. Готовий підпис під плиткою без
  окремого запиту по EPG.
- Картинки віддаються по **http**, не https. На Android це означає або
  `usesCleartextTraffic`, або підміну схеми перед завантаженням.

Локаль сидить у шляху: `ua-uk`, `ua-en`, `ua-ru`.

---

## 2. GET /webapi/v2/public/ua-uk/free-tv/{slug}

Сторінка одного каналу: сам канал, його категорії і **програма на 9 днів
одразу** — сім позаду, сьогодні і завтра.

```
GET https://sweet.tv/webapi/v2/public/ua-uk/free-tv/3554-zradniki-hd
x-device: web
```

Ключі відповіді: `channel`, `channelCategory`, `channelCategories`,
`epgDates`, `currentDate`, `epgItems`, `selectedEpgId`, `epgByChannelDateURL`,
`seoInfo`, `OGInfo`, `twitterCardInfo`, `faqBlock`.

```json
{
  "channel": {
    "id": 3554, "slug": "str", "title": "str", "name": "str",
    "poster_url": "str", "banner_url": "str",
    "icon_small_url": "str", "icon_v2_url": "str",
    "available_without_auth": true, "is_available": true,
    "is_fast_channel": true,
    "catchup": true, "catchup_duration": 7,
    "epg_days_past": 7, "epg_days_future": 2,
    "category": [27, 29, 30, 36, 1000],
    "countries": ["UA"],
    "colour": "#23D3DC"
  },
  "epgDates": [{
    "full_date": "21-08-2026", "date_title": "Сьогодні", "name": "Пʼятниця",
    "is_today": true, "time_now": 1787299859
  }],
  "epgItems": {
    "21-08-2026": [{
      "id": 921293950,
      "text": "Вгадай мелодію Серія 7",
      "time_start": 1787273352,
      "time_stop": 1787276064,
      "time_title": "03:49",
      "available": true,
      "preview_url_ext": "CP6op7cDEgJ1aw==",
      "tv_show_id": 0,
      "slug": null
    }]
  },
  "epgByChannelDateURL": "http://static.sweet.tv/tv/epg/v3/%1$s/%2$s/%3$s.json"
}
```

`is_today` і `time_now` є **тільки** на сьогоднішньому елементі `epgDates` —
решта днів їх не несуть.

---

## 3. GET /tv/epg/v3/{channelId}/{DD-MM-YYYY}/{lang}.json

Програма одного каналу за одну добу, зі `static.sweet.tv`. Шаблон приходить
у відповіді вище (`epgByChannelDateURL`), а не вигадується.

```
GET https://static.sweet.tv/tv/epg/v3/3554/21-08-2026/uk.json
```

Відповідь — **масив**, не об'єкт:
```json
[{
  "id": 921293950,
  "text": "Вгадай мелодію Серія 7",
  "time_start": 1787273352,
  "time_stop": 1787276064,
  "tv_show_id": 0,
  "preview_url": "CP6op7cDEgJ1aw==",
  "preview_url_ext": "CP6op7cDEgJ1aw==",
  "available": true,
  "external_id": "186397"
}]
```

Час — unix-секунди. Дата у шляху — `DD-MM-YYYY`, а не ISO.

Це те саме, що `epgItems` на сторінці каналу, але без решти сторінки: для
рядка «зараз іде» на кілька каналів дешевше, ніж тягнути сторінку кожного.

---

## 4. POST /TvService/OpenStream.json

Головне. Віддає HLS-адресу каналу.

```
POST https://api.sweet.tv/TvService/OpenStream.json
content-type: application/json
x-accept-language: uk
x-device: 1;22;39;2;9.0.24
x-device-id: <той самий uuid, що й у тілі>
Referer: https://sweet.tv/
```
```json
{
  "channel_id": 3554,
  "multistream": true,
  "uuid": "fc2d836e-cbf5-421c-8383-dfa101f3a521",
  "consent": null,
  "accept_scheme": ["HTTP_HLS"]
}
```

Відповідь:
```json
{
  "result": "OK",
  "scheme": "HTTP_HLS",
  "http_stream": {
    "host": {"address": "stitch-ua5.fastad.pro", "port": 80},
    "url": "/main.m3u8?c=3554&dt=2&o=<base64>&p=1&sid=...&u=...&t=t"
  },
  "url": "https://stitch-ua5.fastad.pro/main.m3u8?...",
  "chrome_cast_url": "https://hls13.sweet.tv/stream/<token>",
  "stream_id": 1796626390,
  "update_interval": 300,
  "buffer_params": {
    "min_buffer_ms": 0, "max_buffer_ms": 0,
    "buffer_for_playback_ms": 0,
    "buffer_for_playback_after_rebuffer_ms": 0
  }
}
```

- `url` — готова https-адреса; `http_stream` — та сама, розібрана на host,
  port і path.
- **На Android треба брати саме `http_stream`, не `url`.** Хост реклами віддає
  ланцюг сертифікатів, що закінчується старим коренем *Go Daddy Class 2* з
  підписом SHA-1. Android відхиляє весь ланцюг (`Signature uses an insecure
  hash function`), хоч у ньому ж є сучасний корінь. curl на десктопі такий
  ланцюг приймає — тому з консолі все виглядає справним і не грає на жодній
  приставці. Схема тягнеться далі плейлистом: попросиш по http — варіанти й
  сегменти теж приїдуть по http.
- Хост — **`fastad.pro`, не sweet.tv**: потік іде через вставлення реклами.
  `o=` у query — base64 справжньої адреси на `hlsNN.sweet.tv`.
- `chrome_cast_url` веде на `hlsNN.sweet.tv` навпростець, повз рекламу.
  Некоректно було б називати це задокументованим шляхом.
- `update_interval: 300` — адресу треба переотримувати кожні 5 хвилин.
- `buffer_params` приходять нулями; це «бери свої стандартні», а не «нуль».
- `uuid` клієнт вигадує сам і тримає постійним. Ніде не реєструється.

Майстер-плейлист за цією адресою несе три доріжки: 853×480, 1280×720 і
1920×1080, усі `avc1.42E01E` + `mp4a.40.2`, 25 fps.

---

## 5. POST /TvService/CloseStream.json

```
POST https://api.sweet.tv/TvService/CloseStream.json
x-device: 1;22;39;2;9.0.24
```
```json
{"stream_id": 1796626390}
```

У захопленні відповідає `{"result":"NoAuth"}` — тобто без акаунта закриття не
рахується, і потік просто протухає сам. Викликати не обов'язково.

---

## 6. GET /webapi/v1/public/ua-uk/free-tv

Конфіг сторінки. З корисного — лише шаблон EPG; решта SEO.

```json
{
  "epgByChannelDateURL": "https://static.sweet.tv/tv/epg/v3/%1$s/%2$s/uk.json",
  "faqBlock": null,
  "seoInfo": {...}, "OGInfo": {...}, "twitterCardInfo": {...}
}
```

---

## Чого в захопленні немає

- Платних каналів. Усе тут — `available_without_auth: true`; що потрібно, аби
  відкрити решту, з цього трафіку не видно.
- Catchup. Канали кажуть `catchup: true` і `catchup_duration: 7`, але жодного
  запиту на архівну передачу в захопленні немає — тільки прямий ефір.
- Значення `x-device` для Android TV. П'ятірка чисел розібрана з веб-плеєра;
  який підтип шле телевізійний застосунок, звідси невідомо.
- Пошуку по каналах. Список приходить цілим, і фільтрація — робота клієнта.
