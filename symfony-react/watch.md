# Symfony + React watch

The dated material of the tech watch for this stack: what is merged on the next versions
and worth anticipating, the advisories behind each security floor, and when a deliberate
decision was last re-validated. `symfony-guidelines.md` keeps the floors and the rules,
with no date to go stale; this file keeps the why and the when.

`/gap-sota` reads it at the start of a watch and updates it at the end:

- a radar item whose release has shipped becomes a rule in the guidelines, or nothing if
  it changes nothing we write, and leaves the radar;
- a floor that moves gets its advisories here, and the guideline its new number;
- a decision checked again gets its new date.

**Last watch: 26 December 2026.**

## Security floors: the advisories behind them

| Floor | Advisories | What they close |
|---|---|---|
| PHP runtime ≥ 8.5.14 | 15 advisories of 17 December 2026 (8.5.14, 8.6.1), five critical: `escapeshellcmd()` and the fifth argument of `mail()` leaving shell metacharacters unescaped under a gbk locale (CVE-2026-128988), `mysqli_real_escape_string()`, `PDO::quote()` and emulated prepares leaving a byte unescaped on a `gb18030` connection (CVE-2026-151070), two memory corruptions in the Apache module (CVE-2026-151113, CVE-2026-150630) and one in the JIT (CVE-2026-150691) | the highs include temporary files of aborted requests filling the disk under FPM (CVE-2024-8928) and an unbounded loop in `DateTimeZone::getTransitions()` (CVE-2026-150739). Clever published 8.5.14 and 8.6.1 the same day |
| | 17 advisories of 19 November 2026 (8.5.13), six critical: FPM request smuggling (CVE-2026-129289), remote code executions through the session serializer (CVE-2026-115560), partially overwritten session files (CVE-2026-126714) and a timezone cache use-after-free (CVE-2026-129496), plus two use-after-free in 8.5 only (CVE-2026-129474, CVE-2026-129182) | Clever published 8.5.13 the same day, and lifted the `zend.exception_ignore_args=On` it had set as a mitigation since 8.5.12 |
| | CVE-2026-109618, CVE-2026-109619 (8.5.12, 21 October 2026, CVSS v4 9.2) | two unauthenticated remote code executions on any PHP serving web requests; Clever published 8.5.12 the same day and redeploys PHP apps onto it automatically |
| | 8.5.11 | TLS hostname verification falling back to the CN, credentials leaking across origins on HTTP stream redirects, an FPM IPv6 ACL bypass |
| | CVE-2026-17543 (8.5.9) | a SQL injection in ext-pgsql through `pg_insert()`/`pg_update()`/`pg_select()`/`pg_delete()` |
| Symfony ≥ 8.2.2 (or 8.1.15) | 71 advisories (64 CVEs) of 16 December 2026 on 21 packages, one critical and 20 high: the PSR-7 bridge letting a `#` in the query string bypass `UriSigner` and poison `HttpCache` (CVE-2026-149647, critical), `FileBag` building uploaded files that point to any server file from a crafted multipart request (CVE-2026-149603), remember-me cookies logging in the user of another provider with the same identifier (CVE-2026-149632), `UriSigner` fooled by parameter names PHP reads differently (CVE-2026-149628), `PdoSessionHandler` and `RedisAdapter` dropping TLS and sending the password in clear (CVE-2026-151726, CVE-2026-149635, CVE-2026-149637), and memory or CPU exhaustions in Mime, the Serializer, the Validator and HtmlSanitizer | the mediums include a session ID kept from the client at login (CVE-2026-149629), forwarded headers sent on several lines letting a client choose its IP (CVE-2026-149622), and compiled security expressions missing their parentheses (CVE-2026-151742); the low ones a request beyond `post_max_size` skipping the CSRF check of `Form::submit()` (CVE-2026-149616). Measured on a project's lock at 8.2.0: 76 Symfony advisories, five of them of 10 December |
| | five advisories of 10 December 2026 (8.2.1, 8.1.14), one high | the Image constraint decoding images it already rejected (CVE-2026-151744), a password over 4096 bytes breaking every later form submission of an HTTP worker (CVE-2026-149649), `NoPrivateNetworkHttpClient` making its decorated client follow redirects (CVE-2026-151745) |
| Symfony UX ≥ 3.9.1 (or 2.36.5) | six advisories of 16 December 2026, no severity given | five XSS in `ux-icons` (attribute names printed unescaped, `data-*` attributes that start Stimulus controllers, non-SVG elements, DTD entities hiding `javascript:` URLs, a NUL byte in Iconify bodies: CVE-2026-152728 to CVE-2026-152732, four completing the fix of CVE-2026-55877), and `ux-turbo` exposing private updates through Mercure topics (CVE-2026-152716) |
| | 23 advisories of 25 November 2026 (8.1.12, 8.2.0), seven high: HttpClient letting the `Proxy` header of a request choose the proxy of outgoing requests in HTTP workers under the CLI SAPI (CVE-2026-134792), two ExpressionLanguage parsing paths an untrusted expression can hang (CVE-2026-134791, CVE-2026-133760), `CsvEncoder` nesting rows once per key separator (CVE-2026-133761), `NoPrivateNetworkHttpClient` sending the decorated client's credentials to other origins on redirects (CVE-2026-133757), inline fragments letting forwarded headers change `asset()` and `absolute_url()` (CVE-2026-133743) | the mediums include the Unanimous strategy granting `access_control` rules when one role matches (CVE-2026-133753, a regression of CVE-2020-5275), `#[Ignore]` not enforced on the class a discriminator map picks (CVE-2026-133752), exception dumps from HTTP workers under the CLI SAPI without `APP_RUNTIME_MODE` (CVE-2026-133762), and the Mailer's `require_tls` bypassable by a man in the middle (CVE-2026-133751) |
| | 21 advisories of 4 November 2026 (8.1.11), six high: `DataUriNormalizer` reading any server file (CVE-2026-121623), the Serializer building `UploadedFile` from request data (CVE-2026-118515), a YAML exponential parse (CVE-2026-123792), a Filesystem `Path` escaping its base through `://` (GHSA-6prc-h956-hxjq), a `ScopingHttpClient` credential leak (CVE-2026-121971), X509 DN parsing (CVE-2026-118513) | the mediums include a HEAD request bypassing method-restricted `access_control` (GHSA-jrf8-gvm4-7cgh) and dotted keys bypassing `#[Ignore]` in `ObjectNormalizer` (GHSA-hqp2-7rr8-hf26) |
| | GHSA-7rpj-w9pf-39rr, CVE-2026-109449 (8.1.9, 14 October 2026) | a deeply nested expression crashes the process, and `#[Assert\ExpressionSyntax]` hands that parser to user input; the first fix, in 8.1.6, was incomplete |
| | 8.1.6, 8.1.7 | a Yaml inline lexer recursion reachable through `#[MapRequestPayload]` when the Yaml component is installed, and a ReDoS on `Cache-Control` |
| EasyAdmin ≥ 5.11.2 | 22 advisories of 15 December 2026 (GHSA-cvr9-v475-4f6g and following, listed in the v5.11.2 release notes), medium and low, no backport to 5.10 | an upload stored with a `.php` extension when the file name pattern ends in `[name]`, custom actions running on entities `setEntityPermission()` denies, removed custom actions losing their `setPermission()` and `disable()`, disabled new and edit forms saved without the CSRF check, `FileField` storing HTML files or overwriting files through backslashes, search, sort and autocomplete still reaching restricted fields |
| EasyAdmin ≥ 5.10.4 | nine advisories of 25 November 2026 (GHSA-v773-mfpm-hqgq, GHSA-x7m7-8grf-r6m2, GHSA-rrpv-c5fp-ppxr, GHSA-f7rw-7wx5-3c54, GHSA-4jgw-cjw7-8j52 and four more), medium and low | `setPermission()` on form tabs, columns and fieldsets only hiding their heading, search, sort and autocomplete using fields and pages the user cannot access, the `routeParams` of `routeName` URLs passed as controller arguments, Flysystem file fields looking up files outside the upload directory |
| EasyAdmin ≥ 5.10.2 | twelve advisories of 17 November 2026 (GHSA-4374-hggj-v34v and following, listed in the v5.10.2 release notes) | CRUD routes ignoring the dashboard's `routeOptions` and bypassing `access_control`, stored XSS from an SVG in `ImageField`, an upload stored outside its directory |
| EasyAdmin ≥ 5.5.1 | GHSA-g2fm-8hr4-j82h (August 2026, CVSS 8.1) | the `routeName` of custom actions substituted after the firewall was evaluated, bypassing URL-pattern `access_control` |
| Twig ≥ 3.32.1 | four advisories of 21 December 2026 (CVE-2026-156285 to CVE-2026-156288) | outside the sandbox, the blocks of an `{% embed %}` and macros (and blocks defined in them) ignored the strategy of an enclosing `{% autoescape %}`; two sandbox bypasses (`__toString()` policy through array union and arithmetic, interleaved sandboxed renders) |
| Twig ≥ 3.31.1 | eleven advisories of 24 November 2026 (CVE-2026-133763 to CVE-2026-133773), medium and low | mostly sandbox allow-list and `__toString()` policy bypasses; outside the sandbox, a variable named like a macro import alias of another scope lost its autoescaping (CVE-2026-133771) |
| Twig ≥ 3.27 | CVE-2026-48805 to CVE-2026-48808 | |
| PHPUnit ≥ 13.4.4 | GHSA-9vw2-f4vp-x7gf | PHPT tests run with coverage in a fixed-name `/tmp/phpunit-phpt` directory another local user can plant code in |
| Vite ≥ 8.3.7 | GHSA-p4f5-76q4-ffq7 (10 November 2026, critical, CVSS v4 9.1) | remote code execution through the `__vite-browser-external` virtual module on a dev server exposed to the network |
| | three advisories of 6 October 2026 (8.3.3) | files outside `server.fs.allow`, the first bytes of any file through `?vite-wasm-instance`, cross-origin script execution through a custom middleware |
| Zod ≥ 4.6.6 | GHSA-mrhx-c7xc-m3w5 (high) | `$ZodArray` accumulates one issue per failing element with no cap, so a large array against a schema without a length limit runs the process out of memory |
| PostgreSQL 18.7 / 17.12 | 52 CVEs (upstream 12 November 2026, published by Clever on 13 November) | the reindexing after an in-place update and the `NOT NULL NO INHERIT` constraints that make a migration to 18 fail: the guideline names them (§8) |
| FrankenPHP ≥ 1.14.3 (the upgrade path, §1) | six advisories of 24 December 2026, three medium and three low, and a high one in the Mercure hub it bundles (GHSA-rfxm-m5vr-5j49) | one Mercure subscriber stalling publishing for the whole hub through a crafted URL Pattern; HTTP/3 early data reaching PHP with an unverified `REMOTE_ADDR` (GHSA-gvm3-m7rw-gpvq). Two are closed by the documentation only: PHP sources served from a FAT document root (GHSA-qvv6-x7vg-cj95), an embedded app kept from starting (GHSA-232x-8crf-5xq4). On 26 December Clever has announced no 1.14.3 |
| | 13 advisories of 17 December 2026, GHSA-629j-9g2w-m748 the only high one | a `root` built from request data accepting `..`, so PHP runs scripts outside the document root; in worker mode, the `SID` constant carrying the previous request's session ID (GHSA-6ch7-hcgm-ch56), a request body leaking (GHSA-hcv2-j2xv-j358), a rejected request re-running the previous one's post-handler (GHSA-75j9-f38w-7vc9); `try_files` and opaque request targets bypassing path rules. Clever ships 1.14.2 since 17 December, with PHP 8.6.1 only: its default FrankenPHP, 1.13.6 on PHP 8.5.13, has neither fix |
| | three advisories of 3 December 2026, two high: GHSA-2v8j-j26h-cpx5 (CVSS 7.0), GHSA-h69m-723r-5w86 (CVSS 7.4); GHSA-hg2f-3j3f-v3r3 (medium) | with the OPcache JIT, `getenv()` returns a freed string a request can refill, defeating a secret read through it; a `%00` in a placeholder `root` runs a non-PHP file such as an uploaded image; a `match` worker takes `PATH_INFO` after any `.php` segment, so `/x.php/admin` dodges a Caddy rule on `/admin*`. Every version up to 1.14.0 is affected and the 1.13 line gets no fix; on 6 December Clever offers 1.13.6 (PHP 8.5) and 1.14.0 (PHP 8.6), neither patched |
| | 17 advisories of 5 November 2026, GHSA-j99q-3wr8-xj43 the only high one | `php_server` running non-PHP files as PHP, and sixteen medium or low issues |

## Decisions re-validated

- **No API Platform**: re-validated in October 2026, still true with API Platform 5.0, a
  cleanup major that changes nothing in the reasoning; again on 16 December 2026, with 5.1
  in beta, and on 26 December, 5.1.0 being stable since the 19th.
- **PHP-FPM, not FrankenPHP**: benchmarks checked in August 2026. October 2026 confirmed
  the price: seventeen FrankenPHP advisories in one month, most of them in worker mode;
  November added seventeen more on a single day. Re-validated on 29 November 2026: no
  FrankenPHP advisory since, while two of Symfony's of 25 November hit only HTTP workers
  under the CLI SAPI (CVE-2026-134792, CVE-2026-133762). Clever ships FrankenPHP 1.14
  since 26 November. Re-validated on 6 December 2026: three more advisories on 3 December
  (two high, one in worker mode only), and Clever does not ship the fixed 1.14.1 yet.
  Re-validated on 16 December 2026: no FrankenPHP advisory since, and Clever, with no
  images update since 1 December, still ships the unpatched 1.14.0. Re-validated on
  19 December 2026: thirteen more advisories on 17 December, three of them in worker mode
  only, and the fixed 1.14.2 on Clever needs PHP 8.6, which is held back.
  Re-validated on 26 December 2026: seven more advisories on 24 December, the high one in the
  bundled Mercure hub, and Clever still at 1.14.2. Re-assess at every watch.
- **No Rector, no Mago**: decided on 30 October 2026, Mago at 1.59. Re-validated on
  16 December 2026 at Mago 1.66.3: its analyzer extensions (MANA 2.4) still cover no Symfony
  container and no Doctrine mapping; nothing in the release notes up to 1.71.0
  (26 December 2026) announces either.

## Dates and issues to follow

- **PHP 8.6**: on Clever since 26 November 2026 (8.6.0, `CC_PHP_VERSION=8.6`; 8.5 stays
  the default). Held back: PHP-CS-Fixer supports syntax up to 8.5, master
  too (`Metadata::PHP_MAX_VERSION_SUPPORTED`), and refuses 8.6 without
  `setUnsupportedPhpVersionAllowed(true)`. Upstream, APCu 5.2.0 (20 December) and phpredis
  6.4.0 (22 December) are stable, Xdebug is still at 3.6.0alpha1; on 26 December Clever has
  announced no package of them for 8.6. PHPStan 2.4, ParaTest 7.31 and Eris 1.4
  already support it. The trigger: a PHP-CS-Fixer release
  supporting 8.6 syntax. #9944, the tokenizer support, was merged on 10 December, and #9954,
  its CI on 8.6, on 6 December; on 26 December no release carries them (3.95.33, of
  3 December, is the latest), and #9999, « PHP 8.6 initial compatibility », is open and
  marked blocked. Clever moved 8.6 to 8.6.1 on 17 December, and is not the laggard: on
  30 November, Scalingo had 8.6 since 20 November and Upsun since 25 November, Heroku and
  Laravel Cloud not yet.
- **psalm/plugin-symfony 5.20.0** (26 December 2026) reads the `lazy_proxy` and
  `env_closure` arguments of a Symfony 8.2 container (#480), the crash worked around since
  6 December. Checked that day on a real 8.2 container, not rewritten, with Psalm 7.54.0:
  no crash, and the witness seen at all of its 15 sinks. `tagged_class_map` arguments are
  not in it: #517, closed since, waits for the next release.
- **pnpm 12** has been stable since 26 August 2026. On 26 December, 12.30.0 through corepack
  0.37.0 installed a project of this stack from its frozen lockfile, on Node 22 and without
  the lifecycle scripts. What is owed before the stack moves: a preprod build on Clever,
  with Node 26 and the scripts.
- **Node 26** became the stack's major on 3 December 2026: Node 22 ends on 30 April 2027,
  26 is the active LTS since 28 October and Clever's default Node (26.13.1). Node ships no
  corepack since 25, so the hook installs it from npm (`corepack` 0.36 supports 26), into
  `$HOME/.local`: proven on a Clever PHP build on 7 December 2026 (node 26.14.0, corepack
  0.37.0, pnpm 11.29.0). From Node 24.6 (undici 7.13, nodejs/undici#4362), Vitest's jsdom
  environment breaks every `FormData` carrying a file: Vitest turns jsdom's files into Node
  `Blob`s, which undici wraps with the global `File`, jsdom's, so the upload fails
  (`RequestContentLengthMismatchError`) and msw's `request.formData()` throws. Not fixed in
  Vitest 5.1.2 nor 5.2.0-beta.3 on 26 December: vitest-dev/vitest#11587 (sending)
  and #9135 (reading) are open, the fix in #11300 was closed unmerged. Until a release
  fixes both, the jsdom setup carries the shim of reactony §9; remove it the day one does.
  Since 1 December, Clever's `CC_NODE_VERSION` takes precedence over
  `engines.node`. Node 26.15.0 (9 December 2026) closes four high advisories, all in HTTP/2,
  TLS and crypto; 26.15.1 (17 December) a critical one, a `JSON.parse()` use-after-free on
  malformed nested input that crashes the process and was shown to run code
  (CVE-2026-143945, every 26.x before it, not 22 nor 24). Clever ships 26.15.1 since
  17 December. No floor on this stack: Node only builds the assets, from JSON the repository
  holds. Where Node serves requests, the floor is 26.15.1 (`tanstack-start/`).

- **The EasyAdmin theme overrides** (`easyadmin/easyadmin.css`, written against 5.11.2 on
  16 December 2026): at each watch, check every rule of the file against the EasyAdmin
  releases since; one the bundle now covers leaves the file, and the projects drop it at their
  next `/gap-code`. The list bounded to the screen waits on EasyCorp/EasyAdminBundle#7902,
  whose fix, PR #7914, was open and judged broken in review that day. Re-checked on 26 December
  2026 against the CSS sources of 5.12.0, not in a browser: no rule leaves the file, and #7902
  and #7914 are still open.

- **Clever's shared PostgreSQL cluster** (the free `dev` plan, Paris) was still on 18.6 on
  6 December 2026, below the 18.7 floor, and the API offers it in major 18 only, while
  dedicated plans reach 19. Decided that day: a preprod takes a dedicated plan
  (XXS Tiny Space) rather than wait for Clever (`symfony-guidelines.md` §14).

## Symfony 8.3 radar

Symfony 8.2.0 shipped on 28 November 2026; its radar items became rules in
`symfony-guidelines.md` (« Moving to 8.2 » in §14). The 8.3 branch, read on 3 December
2026 (`UPGRADE-8.3.md`), and again on 16 and 26 December, when what had been merged since touched
nothing we write (the default options of HttpClient, `PUBLIC_ACCESS` rules, bundle
constructors, the Redis transport):

- **`PdoSessionHandler` creates its time columns as `BIGINT`** on PostgreSQL: an `INT`
  column overflows on 19 January 2038, and saving a session whose expiry passes that date
  fails. Existing tables are not changed; a table under Doctrine's schema tooling gets
  the `ALTER` generated, a table created by hand needs it written. The Cache
  (`DoctrineDbalAdapter`, `PdoAdapter`) and Lock (`DoctrineDbalStore`, `PdoStore`) tables
  change the same way.
- **`*` deprecated as a validation group name**, reserved for future use.
- **`Cascade` also validates the objects behind an interface-typed property**, a Doctrine
  `Collection` for example: a DTO or an entity that carries it validates more than before.

Also worth watching, outside the core:

- **Doctrine ORM 3.7** deprecates string sort directions in favour of the `SortDirection` enum, and `TypedExpression` in favour of `ExpressionWithReturnType`; it brings cursor-based pagination. It needs **EasyAdmin ≥ 5.6**, which silences the `SortDirection` deprecation. **DBAL 4.5** adds DateTime types stored in UTC and deprecates `SimpleArrayType` and `Column::getType()` (use `getTypeName()`).
- **Doctrine ORM 3.8** (14 November 2026) makes the second-level cache require a marker package (`doctrine/orm-plugin-second-level-cache`), so Doctrine can count its users before deciding to move it out or drop it, and keeps the `INDEX BY` keys in `OffsetPaginator` results; **DBAL 4.6** deprecates the mutable date/time types, and schema introspection now maps to the immutable ones.
- **Doctrine ORM 4**: still no alpha on 16 December 2026, only a `4.0.x-dev` branch and a 4.0.0 milestone without a due date; the direction is confirmed (PHP 8.4 minimum, built entirely on native lazy objects).
- **Twig 4.0.0-BETA3** (21 December 2026); EasyAdmin allows Twig 4 since 5.11. The 3.x deprecations to clear before it include those of 3.29: macro calls without parentheses, duplicate macro definitions.
