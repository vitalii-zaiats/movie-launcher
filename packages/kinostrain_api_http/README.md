# kinostrain_api_http

`package:http` transport for [`kinostrain_api`](../kinostrain_api).

```dart
import 'package:kinostrain_api/kinostrain_api.dart';
import 'package:kinostrain_api_http/kinostrain_api_http.dart';

final api = KinostrainApi(transport: HttpTransport());
```

Pass your own client to reuse a connection pool or to layer on retry, caching
or logging:

```dart
import 'package:http/retry.dart';

final api = KinostrainApi(
  transport: HttpTransport(client: RetryClient(http.Client())),
);
```

A client you supply stays yours: `HttpTransport.close()` only shuts down one it
created itself.

The adapter hands raw bytes to the client rather than a decoded string,
because the API answers `application/json` with no charset — `http` would
otherwise fall back to latin-1 and mangle every Cyrillic title.
