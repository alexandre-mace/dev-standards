# Symfony Guidelines

> **Last watch: 26 December 2026** (`/gap-sota`), start from this date on the next run; the dated material of the watch (the next-version radar, the advisories behind each security floor, when a decision was last re-validated) is in `watch.md`. Reference versions verified: PHP: the newest minor CleverCloud publishes (at this watch 8.5.14, Clever's default line since October 2026; floor 8.5; **security ≥ 8.5.14**; 8.6 on Clever but held back, see « PHP 8.5 » below), Symfony 8.2.2 (**security ≥ 8.2.2**, or 8.1.15 on the 8.1 line; moving to 8.2: §14 « After a Symfony version bump »), Symfony UX 3.9 (**≥ 3.9.1**, security), Doctrine ORM 3.8 / doctrine-bundle 3.4 / DBAL 4.6 (**≥ 4.5.1**, see §8), PHPUnit 13.5 (≥ 13.4.4, security; ParaTest 7.31 requires `^13.5.1`: see §13), PHPStan 2.4 (Turbo), PHP-CS-Fixer 3.95 (`@Symfony` ruleset; `@PHP8x5Migration`, `@PHP85Migration` being its deprecated alias), Foundry 2.18 (**≥ 2.10.3**), dama 8.8 (PHPUnit 13 supported), Eris 1.4, EasyAdmin 5.12 (**≥ 5.11.2 required**, security; ≥ 5.6 with ORM 3.7), Twig 3.32 (**≥ 3.32.1**, security), sentry-symfony 6.0 (moving from 5.x: « Logging & Sentry »), nelmio/api-doc-bundle 5.14, zenstruck/messenger-monitor-bundle 0.9, PostgreSQL 19 (19.0 on CleverCloud, where 18.7 stays the default; floor 17), Symfony Reprise 1.6 (Vite integration, see reactony §6), VichUploader 3.0.

## Routing: what to read for which task

Read the **playbook + Definition of Done** (below) and the **anti-patterns (§18)** for every task; then only the sections that apply, not the whole file.

| Task | Sections |
|---|---|
| New API route | §3 Controller, §4 Dto, §2 Domain |
| File upload | §4 (+ reactony §2) |
| Business rule / calculation | §2 Domain, §15 What to create when |
| Entity / DB query | §8 Entity, §7 Repository |
| External API / rate limit / webhook | §6 Api, Logging & Sentry |
| Console command / cron | §11 Command, §17 Scheduler |
| Async external call | §16 Messenger |
| Writing tests | §13 Testing (+ reactony §9 on the frontend) |
| Before committing | §14 QA |

## Principles

1. **Domain/ holds the rules**: it decides, validates, computes. It depends on nothing external.
2. **Service/ does the work**: it persists, sends, calls APIs. It makes things happen.
3. **The controller orchestrates**: it wires Domain + Service + Api together. Extract into Service/ when it repeats or overflows.
4. **Native PHP enums**: for any finite set of values (statuses, types, categories)
5. **Constructor property promotion + `readonly`**: modern injection, `private readonly` properties, no manual assignment
6. **No pre-emptive abstraction**: no interface, no ValueObject, no Aggregate unless genuinely needed
7. **`#[IsGranted]`**: method-level security on API routes, no URL-pattern `access_control` for `/api/`

### Deliberate architecture decisions: what we do NOT use, and why

Written down so it isn't re-litigated every session (in an AI-first codebase, the model would otherwise propose these migrations on a loop).

- **No API Platform.** The app is **hybrid** (an API plus many server-rendered Twig pages and EasyAdmin), the endpoints are *action-shaped* rather than CRUD-resource, and the OpenAPI→TS pipeline (the project's types target) already exists. API Platform would add a second paradigm plus state processors for any bespoke logic, so **more** concepts, not fewer. Our `#[MapRequestPayload]` + ObjectMapper + `#[Serialize]` controllers get about 80% of its concision without the cost.
- **No RSC / React Server Components** (see `reactony.md`): Symfony + Twig **is** the server layer already; the React islands are the intentional client leaves. Bolting RSC on means running a Node rendering server next to PHP, for a role PHP already fills.
- **PHP-FPM, not FrankenPHP (for now).** Checked against serious benchmarks: FrankenPHP's classic mode is at parity with FPM, and worker mode only buys back the bootstrap on a SQL-dominated app (1.2x to 1.5x in practice, not the 3x to 4x of hello-world benchmarks), at the price of a whole class of persistent-state bugs (memory leaks, stateful services) and higher RAM. At moderate traffic, FPM costs nothing measurable. The advisory record of worker mode is part of that price (`watch.md`). The upgrade path, the day a trigger appears (CPU spikes, a Mercure or realtime need, shrinking an instance): **classic** mode first (GA CleverCloud runtime; HTTP/3 + Early Hints, low risk; **floor 1.14.2**, which Clever ships only with PHP 8.6, its default FrankenPHP 1.13.6 having no fix: the path stays closed until 8.6 becomes the reference, « PHP 8.5 » below), then worker mode under conditions (sentry-symfony ≥ 5.12, an audit of stateful services and `ResetInterface`, `max_requests` around 1000, a RAM alert, the least critical platform first). Re-assess at every watch.
- **No Rector.** `phpstan-deprecation-rules` already reports every deprecated symbol still called, and the agent fixes them one by one with the tests behind it; Rector would be a second configuration to maintain for a job done a few times a year. Re-assess at a major that rewrites many call sites (Doctrine ORM 4, Symfony 9).
- **PHPStan and PHP-CS-Fixer, not Mago.** Mago (linter, formatter and analyzer in one Rust binary) documents no counterpart of `phpstan-symfony` and `phpstan-doctrine`, which read the container and the mappings, and adopting its formatter means reformatting the whole codebase. PHPStan Turbo already answers the speed argument. Re-assess at every watch.
- **Locks stay in the `DoctrineDbalStore` table, not in PostgreSQL advisory locks**, which 8.2 can take on the app's connection: an advisory lock needs no TTL, but PostgreSQL drops it without a word when the session ends, which our worker listeners and CleverCloud's idle cutoff both cause.

---

## Feature playbook: one-shot

The standard sequence for implementing a full-stack feature. Following it in order avoids round-trip questions and lands a coherent feature the first time.

### 1. Model the backend contract

- **Reading**: identify the entity and its read `#[Groups]` (or write a Formatter for computed URLs, aggregates or cross-entity data)
- **GET filter**: a DTO in `Dto/` with `#[MapQueryString]`
- **Writing**:
  - Payload maps 1:1 to the entity → `#[MapRequestPayload]` on the entity + `#[Assert\...]` on the fields
  - Subset of a large entity → allowlist DTO (`#[Map(target: Entity::class)]`) + `ObjectMapper`
  - No entity → plain DTO
- **File upload**: a **flat** DTO with a `?UploadedFile` property + `#[Assert\File(maxSize: 'XM')]` through `#[MapRequestPayload]` (SF 8.1). `#[MapUploadedFile]` as the fallback. The identifier goes in the route.
- **Schema change**: read `bin/console doctrine:schema:update --dump-sql` before committing, since that SQL is what the deploy hook applies (§19). A column that tightens (non-null, a new unique) on existing rows needs its back-fill command wired **before** the schema line.

### 2. Controller route

- `#[Route(path: '/api/...', methods: [...], format: 'json')]`: `format: 'json'` is **mandatory**
- `#[IsGranted('ROLE_USER')]` on the method or the class: mandatory on `/api/`
- Simple CRUD → EntityManager directly in the controller. Business logic → extract Domain + Service.
- Non-critical external call → catch + `logger->error()` + swallow (the user flow must not break because an upstream is flaky)

### 3. Type generation

- `pnpm types` → TS types + Zod + SDK + queryOptions/mutationOptions into `assets/lib/api/`
- CI: `pnpm types`, then `git diff --exit-code openapi.yaml assets/lib/api/`, catches the drift

### 4. React component

- **Multi-field with validation**: RHF `Controller` + shadcn `Field` + `zodResolver(zSchema from zod.gen)` + `useMutation` + `handleSdkError` + per-field `form.setError`
- **Simple action / toggle / inline edit**: `useMutation` + SDK + `handleSdkError` + toast
- **Dynamic read**: `useQuery({ ...getXOptions({...}) })`
- **Twig mount point**: the mounting bridge renders every island inside `IslandProviders`, so the island writes no provider (reactony §6)
- **Upload**: guard `file.size` on the frontend, with the limit aligned to the backend `Assert\File(maxSize)`

### 5. Cache invalidation

- Any mutation that changes data read elsewhere → `queryClient.invalidateQueries({ ...getXOptions(...) })` in `onSuccess`

### 6. Tests

- **Functional PHPUnit** required for every non-trivial new API route (HTTP contract + DB state)
- **Pure domain** → unit PHPUnit with no mocks + Foundry to build the entities
- **Money math** (calculators, fees, tiers) → property-based through Eris
- **Playwright E2E** required for every new user journey (funnel, payment, signature)
- **React form component** (Zod + RHF) → Vitest + RTL + MSW for the 422 violations
- **Simple React component** (shadcn passthrough) → skip
- **Refactoring a fragile component** → safety net first: tests that pin the current behaviour **before** touching it

Details and setup: section 13.

### 7. Quality gate

`/quality` (or the equivalent) must be green before merge: PHPStan (level 9+), PHP-CS-Fixer, `doctrine:schema:validate --skip-sync`, `lint:container`, oxlint, Knip, Prettier, `tsc --noEmit`, `bin/check-mechanical` (section 14).

**`bin/ci-local` must be green before merge** (CI section below): it replays every CI job,
the PHPUnit, Vitest and Playwright suites included, on the branch merged with main.

**TwigStan runs after PHPStan in `bin/ci-local` and CI**, not in the hook (about 30 s): PHPStan on
the templates, with the context the controllers pass them. A baseline freezes the errors found when
it arrives, so only new ones fail, and its loader boots the kernel in `test`, where `twig` is reachable.
`twigstan.php` calls `analyzeTemplatesWithoutContext()`: without it a template no PHP call renders,
a `template:` route's included, is never analysed; vendor templates (EasyAdmin's) are excluded by path.

### Definition of Done

A feature is only "done" when **every** one of these is green:

- [ ] `/quality` passes
- [ ] `bin/ci-local` passes on the branch merged with main
- [ ] the project's types target produces no drift in `assets/lib/api/` (CI gate: `git diff --exit-code`)
- [ ] `doctrine:schema:validate --skip-sync` OK
- [ ] `lint:container` OK
- [ ] A functional test written for every non-trivial new API route
- [ ] A property-based test (Eris) added for any new money / fees / tier calculation
- [ ] A Playwright spec added for every new user journey
- [ ] `/live-test` run: golden path plus at least one edge case exercised in a browser, console and network clean
- [ ] `#[IsGranted]` and `format: 'json'` present on the new `/api/` routes
- [ ] No anti-pattern from the dedicated section (notably `useEffect+fetch`, `$request->get()`, `new RetryableHttpClient`, `any` outside the RHF `setError`)

---

## PHP 8.5 (CleverCloud runtime)

**The runtime reference is what CleverCloud publishes, not php.net.** The apps are hosted there, so the version to run is the newest minor its images offer. Two sources, at every watch: the "PHP version" table of the runtime doc (`clever.cloud/developers/doc/deploy/applications/php/`), which lists the accepted `CC_PHP_VERSION` values and what the bare `8` resolves to, and the changelog (`clever.cloud/developers/changelog/`) for the announcements. Neither gives the patch number: only `php -v` on an instance does. Pin `CC_PHP_VERSION` to that explicit minor (`8.5`), never the bare major: `8` resolves to Clever's **default** minor at deployment time, so the runtime silently lags the newest branch, then jumps unannounced when Clever moves the default. That happened in October 2026: **8.5 is Clever's default**, for the bare `8` since the 14 October images and for an app with no `CC_PHP_VERSION` at all since the 21 October ones, so such an app moved to 8.5 on its next deployment. Clever warned that a few PECL extensions were not packaged for 8.5 yet, so check `php -m` against the app's needs.

**PHP 8.6 is on Clever (`CC_PHP_VERSION=8.6`) but is not the reference yet**, and Clever is not what holds it back: PHP-CS-Fixer supports syntax up to 8.5 and refuses to run on 8.6 unless the config sets `setUnsupportedPhpVersionAllowed(true)`, an execution its own message warns may modify code in a wrong way. Running production on 8.6 with the formatter on an 8.5 beside it would break the next paragraph's rule, one PHP for local, CI and production, for no gain: the code could not use 8.6 syntax anyway. So the runtime, `CC_PHP_VERSION`, the `composer.json` floor and `config.platform.php` move to 8.6 together, on the PHP-CS-Fixer release that supports it (`watch.md`), after a `php -m` on an 8.6 instance against the app's extensions.

The `composer.json` floor is `>= 8.5`, with `config.platform.php` pinned to `8.5` so dependency resolution matches the runtime, and local and CI run 8.5 too. A project still on `>= 8.4` is a gap for `/gap-code`: the code may use 8.5 syntax that its own floor does not allow. The 8.4 features to use everywhere: explicit nullables (`?Type $param = null`, the implicit form is deprecated), asymmetric visibility (`public private(set)`), property hooks, `array_find()`/`array_any()`/`array_all()`.

**PHP 8.5 features to use**: the pipe operator (`$slug = $titre |> trim(...) |> strtolower(...)`), `clone($obj, ['prop' => $val])` for readonly withers, `#[\NoDiscard]` on methods whose return value must not be ignored, `array_first()`/`array_last()`. To avoid (deprecated in 8.5): non-canonical casts (`(integer)`, `(boolean)`, `(double)`) and `__sleep()`/`__wakeup()` (soft-deprecated in favour of `__serialize()`/`__unserialize()`).

**Security floor: runtime ≥ 8.5.14**, which closes a command injection through `escapeshellcmd()` and a SQL injection through `PDO::quote()` under some multibyte encodings, and, with the floors before it, remote code executions on any PHP serving web requests (the advisories behind this floor and the patches before it: `watch.md`). An instance whose `php -v` says less has not been redeployed since.

**Symfony security floor: 8.2.2**, or 8.1.15 for a project still on 8.1: it closes, among others, a `#` in the query string that lets a client bypass `UriSigner` and poison `HttpCache` through the PSR-7 bridge (critical), a multipart request that points an uploaded file at any server file, remember-me cookies that log in the user of another provider with the same identifier, and a session ID kept from the client at login. **Symfony UX floor: 3.9.1** (2.36.5 on the 2.x line) for `ux-icons`, five XSS through icon markup, and `ux-turbo`, private Mercure updates exposed (the advisories behind these floors and the ones before them: `watch.md`).

## Next Symfony version: see `watch.md`

What is already merged on the next Symfony branch and worth anticipating, and the releases
outside the core worth watching, are in `symfony-react/watch.md` of dev-standards, next
to this file, which `/gap-sota` keeps. An item becomes a rule here at the release that ships it.

---

## 1. `src/` structure
```
src/
├── Controller/          # Orchestration: wires Domain + Service + Api
├── Domain/              # Pure business rules (see section 2)
├── Dto/                 # What crosses HTTP: payloads, GET queries, responses (section 4)
├── Entity/              # Doctrine entities
├── Repository/          # Doctrine queries (specialised ones included)
├── Service/             # Execution: persist, API calls, uploads, PDF... (see section 5)
├── Api/                 # Authenticated external APIs (Hubspot, Discord...)
├── Message/             # DTOs for Messenger (see section 16)
├── MessageHandler/      # Async handlers for those messages (see section 16)
├── Command/             # Console commands (with #[AsCronTask] for the scheduler)
├── Form/                # Symfony Form types: authentication only (reactony principle 6)
├── EventListener/       # Doctrine/HTTP listeners
├── Factory/             # Entity creation with complex initialisation
├── Twig/                # Twig extensions
└── Security/            # Auth handlers
```

### Direction of dependencies

```
Controller  →  Domain + Service + Api + Repository + Dto
Command     →  Domain + Service + Api + Repository
Service     →  Domain + Api + Repository
Domain      →  Entity only (+ other Domain)
```

---

## 2. Domain/: the rules

Every subfolder of `Domain/` is a **business context**.

### Purity is the direction of dependencies, not the absence of attributes

The rule that matters: **Service → Domain ✓**, **Domain → Service ✗**. A Service fetches the data and calls a pure Domain method; Domain never asks a Service to go and fetch something.

Concretely, a Domain constructor **does not inject**: a Repository, `EntityManagerInterface`, `HttpClientInterface`, `LoggerInterface`, `Filesystem`, another `Service`, an `Api/` class, `UrlGeneratorInterface`. Everything Domain needs is passed as a method parameter.

Symfony framework attributes, on the other hand, are **freely allowed in Domain**, the same way `Entity/` uses `#[ORM\Column]`:

- `#[Assert\…]` (Validator)
- `#[Groups]` (Serializer)
- `#[OA\…]` (Nelmio OpenAPI)

That is declarative metadata, not a runtime dependency. The project is Symfony and stays Symfony: no effort spent staying "framework-agnostic".

**Domain/ answers questions like:** "can this step be completed?", "what is this user's score?", "which manager owns this department?"

**If a class needs to go and fetch data** (repository, API, filesystem), it belongs in Service/. If it also holds pure business rules, extract those rules into a separate Domain/ class and call them from the Service.

### Where a DTO and a helper live

The split follows what the object depends on, not how business-like it feels.

- **`src/Dto/<Context>/`**: everything that enters or leaves through HTTP. The payloads of
  `#[MapRequestPayload]`, the queries of `#[MapQueryString]`, the responses an endpoint
  returns. They carry `#[Assert\…]`, `#[OA\…]` and `#[Groups]`.
- **`Domain/<Context>/`**: the business that does not depend on HTTP. Rules, calculators,
  enums, and the data structures exchanged with a partner or a cron, which no route
  receives.
- **A pure technical helper** (text, HTML, Slack mrkdwn, reflection over DTOs) goes in
  `Domain/Support/<Theme>/`, callable from the domain without injection. A helper that needs
  an injected service goes in `Service/`. `EventListener/` and `MessageHandler/` hold only
  listeners and handlers.

### PHP enums

For any finite set of business values. The label lives in the enum, through `label()`.

```php
enum AdvertStatus: string
{
    case Published = 'published';
    case Pending = 'pending';
    case Refused = 'refused';

    public function label(): string
    {
        return match ($this) {
            self::Published => 'Publié',
            self::Pending => 'En attente',
            self::Refused => 'Refusé',
        };
    }

    public static function forForm(): array
    {
        return array_combine(
            array_map(fn(self $c) => $c->label(), self::cases()),
            array_map(fn(self $c) => $c->value, self::cases()),
        );
    }
}
```

Doctrine supports enums natively:

```php
#[ORM\Column(enumType: AdvertStatus::class)]
private AdvertStatus $status = AdvertStatus::Pending;
```

**Naming**: singular (`AdvertStatus`, `MemberType`).

#### Enums exposed in the back office (EasyAdmin v5)

Three rules to avoid fighting the framework:

1. **Let EA handle the round-trip.** As soon as the Doctrine column has `#[ORM\Column(enumType: MyEnum::class)]`, `ChoiceField::new('myField')` detects the cases on its own. Don't add `setChoices()` or `choice_value()`: it breaks the edit form. (We hit this: a redundant `setChoices()` forced a polymorphic `choice_value` to patch it back up.)

2. **Implement `Symfony\Contracts\Translation\TranslatableInterface` on the enum** so EA calls `trans()` and shows a human label instead of the raw value. Reuse `label()`:

   ```php
   use Symfony\Contracts\Translation\TranslatableInterface;
   use Symfony\Contracts\Translation\TranslatorInterface;

   enum AdvertStatus: string implements TranslatableInterface
   {
       case Published = 'published';
       // ...

       public function label(): string { /* ... */ }

       public function trans(TranslatorInterface $translator, ?string $locale = null): string
       {
           return $this->label();
       }
   }
   ```

   No translation files needed: `trans()` returns the string directly.

3. **Never a `TextField` on a property that returns an enum.** EA's `TextConfigurator`
   replaces the enum with its backing value before anything calls `trans()`, so the page
   shows `published` where the user expects the label, and no error says so. The same holds
   for a `TextareaField`. A custom `->setTemplatePath()` is the tolerated alternative, and
   it reads `field.value.label`, never `{{ field.value }}`: `field.value` stays the enum,
   and Twig throws "Object of class X could not be converted to string".

   The whole family is worth one architecture test: walk the getters of every
   `CrudController` by reflection and fail on any enum-returning property configured as
   something other than a `ChoiceField` without a custom template.

#### Migrating a column from `string` to `enumType`

The getter now returns a `BackedEnum`, so every string comparison built on it goes
**silently false**. No error, no log, the branch just stops running. On one project the
`{% if entity.type == 'expense' %}` left behind by such a migration stayed false for six
hours in production, until an unrelated crash on `|title` revealed it.

**Before anything, verify the stored data**: `SELECT DISTINCT` (with counts) on the column, **in production**. Every value must map to a case, and NULL is not the same as the empty string: NULL only needs a nullable enum, while a single `''` row makes `from('')` throw at hydration. The column itself stays varchar (`schema:update --dump-sql` must emit nothing); values that writers can produce but prod has not seen yet still need cases, so grep the writers too.

Sweep, in this order:

1. `grep -rn "\.field ==\|\.field|title\|\.field|capitalize" templates/`
2. `entity.field == 'x'` becomes `entity.field.value == 'x'`, or
   `entity.field == constant('App\\Domain\\X::Case')` to be strict.
3. `entity.field|title` becomes `entity.field.label`. `|title` and `|capitalize` call
   `mb_convert_case()`, which throws on an object.
4. The EasyAdmin CRUDs: a legacy `ChoiceField::new('f')->setChoices(EnumX::forForm())`
   submits strings, and the typed setter throws a `TypeError`. Drop the `setChoices()`
   (rule 1 above) rather than patching it.

A render test on the show and edit pages catches the crashes. It does not catch the
comparisons gone false, which need an assertion on what the page displays.

#### EasyAdmin version floor

⚠️ **Security: EasyAdmin ≥ 5.11.2 required** (the advisories: `watch.md`): before 5.5.1 the `routeName` of custom actions was substituted **after** the firewall was evaluated, and before 5.10.2 CRUD routes ignored the dashboard's `routeOptions`, both allowing URL-pattern `access_control` rules to be bypassed. Before 5.10.4, a field hidden with `setPermission()` still fed the search, the sort and the autocomplete, and a form tab or fieldset under `setPermission()` only lost its heading. Before 5.11.2, a custom action ran on an entity `setEntityPermission()` denies, a disabled new or edit form was saved without its CSRF check, and an upload could be stored with a `.php` extension. 5.11.2 is stricter in ways that change code: search, sort and filters only use the fields visible on `index`, and a `BooleanField` switch needs its field in the `edit` form (or `renderAsSwitch(false)`); read its `UPGRADE.md` before bumping. The `#[IsGranted]` attributes on the controllers stayed effective: our "security by attribute, not by URL pattern" rule was exactly the defence in depth that paid off here.

#### Custom actions (EasyAdmin v5): never read `entityId` from the query

With EA v5's *pretty URLs*, the `entityId` of a custom action (`#[AdminRoute(path: '/{entityId}/…')]`) is a **route parameter**, not a query param. Reading it from the query always returns `null` (symptom: the action believes no entity is selected). (Since EA **5.1**, pretty URLs are the **default mode** and `usePrettyUrls()` has been removed, so stop calling it.)

```php
// ❌ BROKEN since the v5 migration: query->get('entityId') is always null
$id = $context->getRequest()->query->get('entityId');

// ✅ EA has already resolved the entity into the context
$entity = $context->getEntity()->getInstance();
// or type-hint the entity in the signature: public function foo(MyEntity $e): Response
```

Testing an admin action: the `admin` firewall is separate, so use a form login `testadmin`/`testpass` (`config/packages/test/security.yaml`); `loginUser()` doesn't work reliably with an in-memory provider. With an entity provider (`App\Entity\Admin`), build the admin and pass the firewall name: `$client->loginUser($admin, 'admin')`. A `User` logged into `main` gets redirected to `/admin/login`.

#### Custom CRUD actions need `#[AdminRoute]`

Since EasyAdmin 5.0.13, an action declared with `Action::new(...)->linkToCrudAction('foo')`
requires the attribute on the controller method, or route generation ignores it and the
page 500s at render:

```php
#[AdminRoute(path: '/export', name: 'export')]
public function export(AdminContext $context): Response { /* ... */ }
```

The bundle's own `UPGRADE.md` states it. Check with `bin/console debug:router | grep export`.

#### A page extending the EA layout only works through `ea_url()`

Any template that extends `@EasyAdmin/layout.html.twig`, `@EasyAdmin/page/content.html.twig`
included, returns a 500 on its bare URL: `Impossible to access an attribute ("i18n") on a
null variable`. The layout does `{% set ea = ea() %}` then reads `ea.i18n` with no guard,
and the context is only set on URLs generated by `ea_url()` / `AdminUrlGenerator`, which
carry `?routeName=…`. From the menu it works, from a bookmark or a mailed link it breaks.
Still the case in 5.12.0.

Three consequences worth knowing before choosing:

- **Bounce onto the contextual URL** at the top of the action rather than rendering:

  ```php
  if (null === $request->attributes->get(EA::CONTEXT_REQUEST_ATTRIBUTE)) {
      return $this->redirect(
          $adminUrlGenerator->setRoute('<route>', $request->query->all())->generateUrl()
      );
  }
  ```

  Pass `$request->query->all()` so the parameters survive the bounce.
- **Internal links use `ea_url()->setRoute(...)`, never `path()`.** EA carries the
  parameters in `routeParams`, not flat, so read them on all three channels:
  `query->getInt()`, `query->all('routeParams')`, `attributes->getInt()`.
- **The rendering cannot be tested.** The test client builds no context, so the page 500s
  even with the right role. Assert the redirect, never the HTML. A `redirectToRoute()`
  towards such a page has the same problem, which is why its functional test passes while
  production breaks.

**A standalone page avoids all of it**: a full HTML document, no `{% extends '@EasyAdmin' %}`.
The `^/admin` firewall still gates it and a test can assert a 200. Prefer it for a rich
custom page, and keep the EA layout for what genuinely belongs inside the back office.

#### The back-office stylesheet

Every EasyAdmin dashboard loads [`easyadmin/easyadmin.css`](easyadmin/easyadmin.css), copied
as is into `assets/admin/easyadmin.css`; a project without it, or with an older copy, has a gap.
It fixes what the theme leaves wrong, each reason in the file:

- the AA contrast of the sidebar section headers and of a disabled TomSelect;
- a 24 px target for the links of a list cell;
- a list bounded to the screen, its column headers and its row actions menu pinned, so the
  horizontal scrollbar and the « … » menu are reachable without scrolling the whole table.

It is a CSS-only Vite entry linked by `configureAssets()->addRepriseEntry()`, never
`addCssFile()` on a file in `public/`: that URL never changes, and Cloudflare kept serving the
previous version for four hours after a deploy. A rule EasyAdmin comes to ship leaves the file:
`/gap-sota` checks each one against the new releases (`watch.md`).

#### A React back-office page with its own API

Expose its routes under `/admin/api/...`, not `/api/...`, so they stay inside the `admin`
firewall and its session, with an explicit `#[IsGranted]` anyway. Nelmio only scans
`^/api` by default: add `^/admin/api` to `path_patterns` in
`config/packages/nelmio_api_doc.yaml` so the generated SDK and query options cover the
back office like the rest.

### Reference data

For large data sets (departments, regions) that aren't enums:

```php
final class Departments
{
    public const ALL = ['01' => 'Ain', '02' => 'Aisne', /* ... */];
    public static function get(string $code): string { /* ... */ }
}
```

### Business rules (conditions, validations)

Conditions and thresholds, as methods returning a boolean or a decision (`isEligible()`, `shouldNotify()`).

```php
class StepRules
{
    public function isCompletable(UserStep $userStep): bool
    {
        return $userStep->getUserActions()
            ->filter(fn(UserAction $a) => !$a->getIsCompleted() && $a->getRelatedAction()->getIsMandatory())
            ->isEmpty();
    }
}
```

A one-rule `Assert\Callback` on one property is written in the attribute (8.2, PHP 8.5): a `static function (…): bool { return …; }` closure, plus `message`; an arrow function (`static fn`) is a fatal error in an attribute (« Constant expression contains invalid operations »). A method stays for a rule that raises several violations or builds its message.

### Calculator

Business calculations with no side effects. **A Calculator receives all its data as parameters**: it never depends on a repository or a service. That is what makes it pure and testable without mocks.

```php
class ScoreCalculator
{
    public function calculate(array $answers): array { /* ... */ }
}
```

**If a calculation needs data from a repository**, don't put the repository inside the Calculator. Write a Service/ that fetches the data and calls the Calculator:

```php
// Domain/: pure, testable
class ScoreCalculator
{
    public function calculate(array $answers): array { /* ... */ }
}

// Service/: orchestrates: fetches the data, delegates the calculation
class ScoreService
{
    public function __construct(
        private readonly AnswerRepository $answerRepository,
        private readonly ScoreCalculator $calculator,
    ) {}

    public function computeForUser(User $user): array
    {
        $answers = $this->answerRepository->findByUser($user);
        return $this->calculator->calculate($answers);
    }
}
```

### Resolver

Resolves a business value from a key.

```php
class ProjectManagerResolver
{
    public function getByDepartment(string $department): ?string { /* ... */ }
}
```

### Domain exceptions

```php
class StepNotCompletableException extends \DomainException
{
    public function __construct()
    {
        parent::__construct("Toutes les actions obligatoires ne sont pas complétées.");
    }
}
```

---

## 3. Controller: the orchestrator

The controller wires Domain + Service + Api together. It is the first place orchestration goes.

For **simple CRUD** (persist + flush with no logic), the controller uses the EntityManager directly. No need to route a plain save through a Service/.

```php
// Simple CRUD → EntityManager straight in the controller
$this->entityManager->persist($notification);
$this->entityManager->flush();
return $this->json(['ok' => true], 201);

// Business logic → Domain + Service
public function completeStep(UserStep $userStep): Response
{
    // Business rule (Domain)
    if (!$this->stepRules->isCompletable($userStep)) {
        $this->addFlash('error', 'Actions obligatoires incomplètes.');
        return $this->redirectToRoute('...');
    }

    // Execution (Service)
    $this->stepHandler->complete($userStep);

    // External call (Api)
    $this->notificationApi->notify($userStep->getUser());

    return $this->redirectToRoute('...');
}
```

### URL naming convention
One rule, no exception: **one canonical name per feature, spelled out in French for user-visible URLs, English for the API**, never an abbreviation on the URL side.

| Surface | Convention | Example |
|---|---|---|
| Public pages | full French, namespaced by feature | `/aides-agricoles/diagnostic`, `/aides-agricoles/{slug}` |
| Dashboard pages | `/tableau-de-bord/` prefix + the same feature name | `/tableau-de-bord/aides-agricoles/{slug}` |
| Embeds | `/embed/` prefix + the feature name | `/embed/aides-agricoles` |
| REST API | `/api/` prefix + the plural feature name + plural English resources | `/api/aides-agricoles/leads`, `/api/aides-agricoles/diagnostics`, `/api/aides-agricoles/auth/login` |
| Symfony route names | `app_<feature>_<action>` (pages) or `api_<feature>_<resource>_<action>` (API) | `app_aides_agricoles_diagnostic_page`, `api_aides_agricoles_diagnostics_create` |
| Code (classes, folders, namespaces) | an abbreviation is tolerated where one already exists | `AidesAgriController`, `assets/components/aides_agri/` |

**Rules**:
- **No partner branding in the URL** (never `/diagnostic-aides-<partner>-<company>`, always `/aides-agricoles/diagnostic`).
- **Plural for collections** (`/leads`, `/aides`, `/diagnostics`), singular only when the resource has no "list" (`{slug}` is already the identifier).
- **HTTP verbs rather than verbs in the URL**: `POST /diagnostics` is the create, never `/diagnostics/save`.
- **Logical sub-resources**: `/diagnostics/chat`, `/auth/login`, rather than everything flat (`/check-email`, `/login`, `/register` at the feature root).
- **Catch-all last**: with both `/aides-agricoles/{slug}` and `/aides-agricoles/signaler-une-aide`, the slug swallows the other. Either declare the specific route first, or put `priority: -10` on the catch-all.
- **Internal code ≠ URL**: it is fine for `AidesAgriController` to serve `/aides-agricoles/...`. URL consistency wins, and the code can keep its historical abbreviation to avoid a noisy refactor at every product rename.

**A moved URL and a page with no data get no controller** (8.2, in YAML or PHP route files, not `#[Route]`). A URL that moved stays reachable through a route in `config/routes/legacy_redirects.yaml` with `redirect_to_route:` (`redirect_to:` for a path) and `defaults: { permanent: true, keepQueryParams: true }`; a page that only renders a template is a `template:` route.

### `format: 'json'` is mandatory

**Every** `/api/` route must carry `format: 'json'`. Without it, 422 errors arrive as HTML instead of JSON and the frontend cannot parse them. A frequent source of bugs.

```php
#[Route('/api/mon-endpoint', methods: ['POST'], format: 'json')]
```

### API response: `#[Serialize]` (SF 8.1)

The mirror image of `#[MapRequestPayload]` (input): `#[Serialize]` is the **output**. The controller returns the DTO, array or entity directly; the attribute handles JSON encoding, content negotiation and the HTTP status. No more `$this->json(...)` or `new JsonResponse(...)`.

```php
/** @return array<int, ModelSave> */
#[Route('/api/farm-model/saves', methods: ['GET'], format: 'json')]
#[Serialize(context: ['groups' => ['model_save:read']])]
public function getModelSaves(): array
{
    return $this->getUser()->getModelSaves()->toArray();
}
```

Options: `#[Serialize(code: 201, headers: [...], context: ['groups' => [...]])]`. The `#[Groups]` behave **exactly** as with `$this->json(..., ['groups' => ...])`, verified on a real case: byte-identical output, **zero drift** in OpenAPI, SDK or Zod.

**Convention: the default for *new* `/api/*` endpoints returning a DTO or entity.** The attribute is new (8.1, May 2026), so **adopt it going forward** and migrate existing code **opportunistically** (no big bang on `JsonResponse` calls that work; many return trivial `['status' => 'ok']` where it adds nothing).

⚠️ **Gotcha**: a **prose** docblock on the action leaks into Nelmio's OpenAPI `summary` (and into the generated SDK's JSDoc). Keep the docblock **tag-only** (`@return ...`); put implementation notes in an internal `//` comment.

### Targeted tools: reach for them on need, never by default

Listed so you know what to reach for when the **specific** pain shows up:

- **`JsonStreamer` (8.1)**: an encoder generated at cache warmup (no runtime reflection), 50% less RAM and roughly 2x faster. **For** a **large list endpoint under memory pressure** (farm search, map). Not before the profiler asks for it.
- **`cuyz/valinor`**: the most type-safe hydrator around (`list<string>`, `positive-int`, `int<0,42>`, shaped arrays, recursive validation, "a valid object or a throw with a precise message"). **For** parsing **external or untrusted JSON into value objects** (data files, Airtable blobs, scrapers). NOT for HTTP requests, where `#[MapRequestPayload]` + `#[Assert]` is enough; avoid a third hydrator by default.
- **`Clock` (`ClockInterface`)**: injectable, deterministic time. **For** time-dependent business logic and its tests; no direct `new \DateTimeImmutable()` in the domain.

### API route security: `#[IsGranted]`

`/api/` routes are not protected by `access_control` (which works by URL pattern). Use `#[IsGranted]` at method or class level:

```php
#[IsGranted('ROLE_USER')]
#[Route('/api/parcours/upload-image/{fieldId}', methods: ['POST'], format: 'json')]
public function uploadProjectImage(string $fieldId, ...): Response { /* ... */ }
```

For controllers where **every** route needs the same role, put `#[IsGranted]` on the class:

```php
#[IsGranted('ROLE_USER')]
class ProfileController extends AbstractController
{
    // Every method inherits #[IsGranted('ROLE_USER')]
}
```

**An `#[IsGranted]` whose subject reads a `#[MapRequestPayload]`, `#[MapQueryString]` or `#[MapUploadedFile]` argument maps and validates it before voting** (8.2): an invalid payload answers 422 before the 403, so the functional test that asserts the 403 sends a valid payload.

### Every affordance is guarded by the voter of its own action

**The rule applies once an action's permission involves more than a role**: ownership, a
subject, a record status. When the role IS the whole rule (an admin-only button on an
admin page), a raw `is_granted('ROLE_X')` is the rule spelled out, and a voter would be
ceremony; a project with only plain roles legitimately has no voter at all. From the
moment a subject enters, guard each call to action with the voter of the **target
action**, on the subject, never with a raw role and never with the page's own voter:

```twig
{# the page is open to several roles, the buttons are not #}
{% if is_granted('edit', structure) %}…{% endif %}
{% if is_granted('show_groups', structure) %}…{% endif %}
```

A raw `is_granted('ROLE_X')` on a button is the recurring leak: the role sees the page,
clicks, and gets a 403 that reaches Sentry as if it were a bug. On a React island, thread
the verdict as a prop computed server-side with `isGranted(Voter::ACTION, $subject)`,
never re-derive the rule in TypeScript.

**Status is a third dimension, next to role and ownership.** A voter that refuses to edit
a cancelled or paid record has to be mirrored in the UI, and a hardcoded list of statuses
in the front will drift from it. Attach `canEdit` / `canDelete`, computed by the voter, to
each row of the payload instead. When the entities were just hydrated by the same request,
`find($id)` hits the identity map, so there is no N+1 to fear.

Triaging a 403 from Sentry, in order: is there an affordance towards that route guarded by
a raw role (a leak, move it to the voter), is the affordance correctly guarded or absent
(a direct URL or a bookmark, nothing to fix), or does the refusal depend on the record's
status (mirror the voter). And decide which way to align: when the action ought to be
allowed to whoever sees the page, widen the route to the page's voter; otherwise hide the
button.

### Reading request data

Don't use `$request->get()` (removed in Symfony 8.0). Reach into the bags directly:

```php
$request->query->get('page');       // query string (?page=2)
$request->request->get('field');    // body (POST)
$request->attributes->get('id');    // route params (also available as a typed parameter)
```

Prefer the mapping attributes (`#[MapRequestPayload]`, `#[MapQueryString]`) over direct bag access. A query parameter that names an entity or a date is typed as such under `#[MapQueryParameter]` (8.2), not read as an `int` or a `string` and converted in the body: an unknown id then answers 404, so check what the route answered before. A class type skips the attribute's `filter_var` and hands the raw string to `find()`: on an integer identifier, `?id=abc` or a value past int4 answers 500 on PostgreSQL (22P02, 22003). An entity with an integer identifier is therefore read as a bounded `int` (`options: ['min_range' => 1, 'max_range' => 2147483647]`) and found in the body; a UUID identifier, whose conversion error `find()` turns into a 404, is typed as the entity.

### A GET never writes

A route that creates, updates or deletes answers POST (or PUT, DELETE), with a CSRF token
when a session authenticates it. A GET that writes runs again for every copied link,
bookmark and reload: a step link that created a record on each visit, and a quiz results
page that recomputed and saved the score from its query string, so a link sent to someone
else overwrote that member's result. When a third party imposes the GET (a provider's
return URL that cannot POST), the route writes only what a complete, verified answer
justifies, and the exception goes to the accepted deviations of the gap analysis with its
reason.

### Route parameters carry their `requirements`

`{id}` with no requirement matches `abc`, and `find('abc')` reaches PostgreSQL, which
refuses the cast: a 500 for a forged URL, logged as a bug. Constrain each parameter so that
URL never matches the route and answers 404:

```php
#[Route('/api/adverts/{id}', requirements: ['id' => Int4::ID], methods: ['GET'], format: 'json')]
#[Route('/alerts/{token}', requirements: ['token' => Requirement::UUID])]
```

**A numeric id is bounded, not just digits.** `Requirement::DIGITS` (`\d+`) still matches
`99999999999`, and PostgreSQL refuses it for an `int4` column (SQLSTATE 22003): the same
500. Nine digits stay under 2 147 483 647, so one project class in
`Domain/Support/Database/`, `Int4`, holds `ID = '[1-9]\d{0,8}'` for every id route and
`MAX = 2147483647` for every integer a DTO accepts (`#[Assert\Range(max: Int4::MAX)]`);
`check-mechanical` refuses a new `Requirement::DIGITS`, `'\d+'` or `'[0-9]+'`, in a route
attribute as in a YAML route file, and a DTO `Regex` that accepts nothing but digits
(`id-sans-borne`). A `bigint` column would take its own bound.

`Symfony\Component\Routing\Requirement\Requirement` holds the other usual patterns, and a
backed enum parameter takes `new EnumRequirement(MyEnum::class)`.

### A success with no content answers 204

`return new Response(null, Response::HTTP_NO_CONTENT);`, never a 200 carrying `{ok: true}`.
One convention, because a client that reads the body has to know whether there is one: a
project ended with 17 routes answering 200 and 29 answering 204, both inside one
controller.

### Catching around a flush leaves you with a closed EntityManager

`UnitOfWork::commit()` closes the EntityManager in a `finally` block, and not only for
Doctrine's own exceptions: anything a listener throws during the flush (an upload, a
business hook, an event) gets you there. So inside the `catch`, the EM is closed.

Re-rendering the form then works only while everything the page needs is already
hydrated. One extra lazy load, an unloaded relation or an `EntityType` whose choices have
not been resolved yet, and you get "The EntityManager is closed" and a 500: exactly the
failure the catch was written to avoid. The dependency is implicit and invisible when
reading the code.

Two ways out. Redirect instead of rendering, which restarts on a fresh EM at the cost of
what the user had typed. Or keep the render and pin it with a functional test that
replays the failure. To make a listener added inside a test visible to the request, call
`$this->client->disableReboot()`: otherwise the kernel restarts, builds an EM without the
listener, and the test goes green for the wrong reason.

### An action that must not run twice: `#[Lock]`

An action that must not run twice at once for one resource takes `#[Lock('<resource>-{id}', ttl: …)]` (8.2), not an acquire/try/finally by hand: a conflict answers 409. The key keeps the exact string other callers build for the same resource. A string key, `{id}` placeholders included, is taken on `kernel.controller`, before `#[IsGranted]`: on a route whose voter answers 404 to hide a resource, a stranger would learn from the 409 that it exists, so the key there is an `Expression` or a Closure reading `args`, declared below the `#[IsGranted]`, which then runs first. Either way the lock is taken before `#[MapRequestPayload]` maps the body: a key that needs the body reads `request.getPayload()`. A test on the 404 alone proves nothing about the order, since a lock taken first still ends in the same 404: it asserts from the Lock component's log that the stranger's request never tried the lock.

### Answering a failed attribute in the action

An action that answers a failed `#[IsCsrfTokenValid]`, `#[RateLimit]`, `#[Lock]` or `#[IsSignatureValid]` with its own message takes a nullable argument typed with that exception (8.2: `?LockConflictedException $conflict`) and handles it first, instead of checking by hand. An expired form stays with the `kernel.exception` listener (§14 « Moving to 8.2 »).

### Listener order

A listener whose place depends on another names it, `#[AsEventListener(after: LocaleListener::class, before: …)]` (8.2), with no `priority`, instead of a number explained by a comment: the compiler fails on contradictory constraints. Reference it by `::class`, never by a string: a reference to a listener that is not on the event is ignored without a word. The firewall runs as `TraceableFirewallListener` in debug, so in dev and test, and as `FirewallListener` in prod: a listener placed against it names both, through one project constant (`before: FirewallListeners::CLASSES`), since a constraint on `FirewallListener::class` alone holds in prod only, where no test checks it.

### When to extract into Service/

**Always start in the controller.** Controller size is not a problem in itself: a controller with many well-organised CRUD actions can be long without that being a concern. Extract into a `Service/*Handler` when:

1. **Several places do the same thing**: the same combination of calls is duplicated across 2+ controllers, or across a controller and a command
2. **The controller holds extractable business logic**: calculations, complex validation, multi-step orchestration that would read better in a dedicated service

```php
// Service/StepCompletionHandler.php: justified: called from a Controller AND a Command
class StepCompletionHandler
{
    public function handle(UserStep $userStep): void
    {
        if (!$this->stepRules->isCompletable($userStep)) {
            throw new StepNotCompletableException();
        }
        $userStep->setIsCompleted(true);
        $this->entityManager->flush();
        $this->externalApi->sync($userStep->getUser());
        $this->notificationApi->notify($userStep->getUser());
    }
}
```

### Sub-modules

When a feature reaches 3+ controllers:

```
Controller/
├── Product/
│   ├── ProductController.php
│   ├── ProductReviewController.php
│   └── FavoriteProductController.php
```

---

## 4. Dto/: the API payloads

DTOs for `#[MapRequestPayload]`, `#[MapQueryString]` and `#[MapUploadedFile]`. The React counterpart (SDK, forms, 422 handling) lives in `docs/reactony.md`.

### When to create a DTO

- **GET filters**: `#[MapQueryString]` on a DTO (filters are not an entity)
- **POST write, dedicated entity**: no DTO, use the entity directly
- **POST write, subset of a large entity**: allowlist DTO + `ObjectMapper` (below)
- **POST write, no entity**: a plain DTO (`BugReportPayload`, `ChatbotQuestionPayload`)
### Allowlist DTO + ObjectMapper (partial update)

When the payload updates a subset of fields on an existing entity (a User profile, say), a DTO serves as the **allowlist** and the `ObjectMapper` (`symfony/object-mapper`) maps the fields onto the entity:

```php
use Symfony\Component\ObjectMapper\Attribute\Map;

#[Map(target: User::class)]
class SaveProfilePayload
{
    public ?string $firstName;    // Uninitialized if absent from the JSON, so ObjectMapper skips it
    public ?string $lastName;
    public ?string $phone;
}
```

**Important**: no constructor, no `= null`, no `readonly`. The properties stay uninitialized when the JSON doesn't carry them.

The ObjectMapper also supports richer transformations:

```php
#[Map(target: 'emailAddress')]     // map onto a different property name
public ?string $email;

#[Map(transform: 'strtolower')]    // transform the value before mapping
public ?string $username;

#[Map(if: false)]                  // skip this property
public ?string $debugOnly;
```

Symfony 8.1 rounds the component out:

- `#[Map(source: ...)]` can be declared **on the target class**: the input DTO stays attribute-free when it is the target that knows the mapping
- An `IsNotNull` condition: map the property only when the source value is non-null (an alternative to the "uninitialized property" pattern for partial updates; both are valid, and the uninitialized pattern remains the default documented here)
- `MapCollection(targetClass: ...)` to map collections of objects

```php
public function save(
    #[MapRequestPayload] SaveProfilePayload $payload,
    ObjectMapperInterface $objectMapper,
): Response {
    $objectMapper->map($payload, $this->getUser());
    // ...
}
```

### Coercing empty strings to `null` for nullable enums

React forms (react-hook-form) default uninitialized fields to `""`. Symfony's `BackedEnumNormalizer` calls `Enum::from('')`, which throws a `ValueError`, so the user gets a 500. For every nullable enum-backed field exposed to a React form, coerce the empty string to `null` before denormalization:

```php
public function save(Request $request, DenormalizerInterface $denormalizer): Response
{
    $data = $request->getPayload()->all();

    // react-hook-form sends "" when an enum select is left empty.
    // MemberType::from('') throws a ValueError, so a 500 without the coercion.
    foreach (['type', 'ppHorizonInstallation'] as $enumField) {
        if (isset($data[$enumField]) && '' === $data[$enumField]) {
            $data[$enumField] = null;
        }
    }

    $denormalizer->denormalize($data, User::class, 'array', [
        AbstractNormalizer::OBJECT_TO_POPULATE => $this->getUser(),
        AbstractNormalizer::GROUPS => ['user:write'],
    ]);
    // ...
}
```

The frontend alternative is to omit the key when it is empty. The backend stays defensive either way.

Since 8.2 the ObjectMapper converts a `string` or `int` into the target's backed enum, and back, with no `transform`. It calls `from()`, so a field that can be emptied sends `null`, or keeps the coercion above.

An identifier the payload stores without loading its entity is checked by `#[EntityExists(entityClass: …, identifierField: …)]` (8.2), never by a custom validator; an identifier the controller loads anyway keeps its `find()` and null check.

### A password's upper bound counts bytes

The hasher refuses a password longer than `PasswordHasherInterface::MAX_PASSWORD_LENGTH`,
4096 bytes measured with `strlen`, by throwing `InvalidPasswordException`. `Length` counts
code points by default, so with `Length(max: 4096)` a password of 2,102 accented
characters (4,202 bytes) passed the DTO of a public login route and the hash turned it into
a 500. Bound it the way the hasher counts:

```php
#[Assert\Length(max: PasswordHasherInterface::MAX_PASSWORD_LENGTH, countUnit: Assert\Length::COUNT_BYTES)]
public string $password;
```

The lower bound stays in characters, and its TypeScript twin counts the same unit:
`value.length` counts UTF-16 code units, `[...value].length` code points, so a password of
emojis passed the button and then took a 422.

### File uploads: `UploadedFile` in the DTO (SF 8.1)

Since Symfony 8.1, `#[MapRequestPayload]` maps `UploadedFile` objects straight into the DTO on `multipart/form-data` requests (`$request->request` and `$request->files` are merged before denormalization). That is the default pattern for an endpoint taking a file plus text fields: one parameter, one validation surface:

```php
class UploadAvatarPayload
{
    public ?string $caption = null;

    #[Assert\NotNull]
    #[Assert\Image(maxSize: '5M', mimeTypes: ['image/jpeg', 'image/png', 'image/webp'])]
    public ?UploadedFile $avatar = null;
}

public function upload(#[MapRequestPayload] UploadAvatarPayload $payload): Response { /* ... */ }
```

Rules:
- **An `Image` constraint lists its `mimeTypes`.** Without them it accepts `image/*`, SVG
  included, and with no dimension option it never opens the file. A photo takes the
  formats of a photo (JPEG, PNG, WebP, and `image/heic` and `image/heif` where phones send
  them), never SVG: an SVG is an XML document, and the renderer ImageMagick picks for it
  may follow the files and URLs it references. The type is guessed from the content, not
  the extension.
- **A `File` constraint bounds the type with `extensions` alone**, in the map form when the
  types matter (`extensions: ['pdf' => 'application/pdf']`): each extension then checks
  the MIME type it names, or those Symfony derives from it. Since 8.2, a `mimeTypes` set
  beside it is no longer narrowed to the matched extension: a PNG renamed `.pdf` passes
  `extensions: ['pdf', 'png']` with `mimeTypes: ['application/pdf', 'image/png']`.
- **Imagick is the fallback for the formats GD cannot read (HEIC), not for whatever GD
  refused.** A member's SVG passed the constraint, GD could not decode it, and the fallback
  handed it to `new \Imagick()`. On the server, ImageMagick runs behind a `policy.xml` that
  refuses the `URL`, `MSL`, `MVG` and `MSVG` coders; `convert -list policy` on the instance
  shows the one actually loaded.
- **Flat DTO**: keep the upload payload flat; an `UploadedFile` inside a nested object is a smell, flatten it.
- The identifier goes in the route (`{fieldId}`), not in the payload.
- `#[MapUploadedFile]` remains the fallback (a lone file with no text fields, or a case that doesn't fit the flat DTO). Never `$request->files->get()` or `$request->request->get()`.
- Once adopted, check that Nelmio describes the multipart body properly in `openapi.yaml`: the drift gate catches an SDK regression.
- **VichUploader: 3.x.** 2.x is in maintenance only: migrate. PHP ≥ 8.3; annotations are gone (attributes from `Mapping\Attribute` only); `NamerInterface::name()` and `DirectoryNamerInterface::directoryName()` take `object|array`; `PropertyMapping`, `PropertyMappingFactory` and the metadata readers are final, so a test mocks the new interfaces instead. New: a `vich:cleanup` command for orphaned files.

### Other `#[MapRequestPayload]` options (SF 8.1)

- `mapWhenEmpty: true`: denormalize even an empty payload
- Dynamic `validationGroups` through a `Closure`/`Expression` evaluated on the resolved arguments
- Variadic arguments: `#[MapRequestPayload] Price ...$prices` maps a JSON array of DTOs
- A `list`-typed property receives a list (8.2): an array that fails `array_is_list()` is deprecated, and rejected in 9.0, so a payload of `{"0": …, "2": …}` is the client's bug. A property renamed by `#[SerializedName]` is read from its serialized name only; the PHP name is deprecated

---

## 5. Service/: the execution

Service/ makes things happen: it persists, sends, uploads, exports, scrapes, formats.

| Pattern | Use |
|---------|-------|
| `*Handler` | Reused orchestration (Domain + Api + persist) |
| `*Formatter` | Entity → array transformation when `#[Groups]` isn't enough (cross-entity data, S3 URLs) |
| `*PdfGenerator` | PDF export |
| `*CsvExporter` | CSV export |
| `*FileUploadHandler` | File uploads |
| `Scrapers/*Scraper` | Scraping external sites |

> PDF: for documents with contractual value (invoices, contracts), the target is `sensiolabs/GotenbergBundle` (Chromium rendering, a path to Factur-X). dompdf stays acceptable for simple documents (a CSS 2.1 engine, no flexbox or grid), with one constraint: **dompdf ≥ 3.1.6**, the security release fixing six advisories (including a chroot validation bypass).

For simple serialization, prefer `#[Groups]` directly on the entity (see reactony.md).

Services use **constructor property promotion** with `private readonly`, systematically:

```php
class StepCompletionHandler
{
    public function __construct(
        private readonly EntityManagerInterface $entityManager,
        private readonly StepRules $stepRules,
        private readonly NotificationApi $notificationApi,
    ) {}
}
```

---

## 6. Api/
External APIs with authentication. URLs and credentials in `.env`, injected through `services.yaml`.

### Retry configured at the DI level, not in the service

`retry_failed` lives once in `default_options`, and each scoped client inherits it: a
client's own `retry_failed` is completed key by key from it. FrameworkBundle does that
merge inside one file only, so a scoped client declared in another config file inherits
nothing: declare every scoped client beside `default_options`.

```yaml
default_options:
    max_duration: 30          # the whole request, its retries included
    retry_failed:
        max_retries: 3
        delay: 1000
        multiplier: 2
        max_delay: 10000      # mandatory, see Retry-After below
        http_codes:
            0: !php/const Symfony\Component\HttpClient\Retry\GenericRetryStrategy::IDEMPOTENT_METHODS
            423: ~
            425: ~
            429: ~
            500: !php/const Symfony\Component\HttpClient\Retry\GenericRetryStrategy::IDEMPOTENT_METHODS
            502: !php/const Symfony\Component\HttpClient\Retry\GenericRetryStrategy::IDEMPOTENT_METHODS
            503: ~
            504: !php/const Symfony\Component\HttpClient\Retry\GenericRetryStrategy::IDEMPOTENT_METHODS
            507: !php/const Symfony\Component\HttpClient\Retry\GenericRetryStrategy::IDEMPOTENT_METHODS
            510: !php/const Symfony\Component\HttpClient\Retry\GenericRetryStrategy::IDEMPOTENT_METHODS
```

- **The codes are Symfony's default (`GenericRetryStrategy::DEFAULT_RETRY_STATUS_CODES`),
  except 502.** The default replays on every method the refusals that processed nothing
  (423, 425, 429, 503), and a transport failure (0) or a 5xx that may follow the work (500,
  504, 507, 510) on idempotent methods only: replaying a POST after a timeout submits the
  HubSpot form or creates the Zoho request twice. The default also replays 502 on every
  method, but a gateway may have relayed the request before losing the response: it joins
  the idempotent ones. Writing a code replaces the whole default list, hence the full map.
- A client whose upstream may have worked before a 503 restricts it too, with the reason
  in a comment beside it.
- **Never `retry_failed: false` to protect a lock or a duplicate.** It also drops the
  replay of a GET after a network cut. Bound the worst case instead (below).

**`Retry-After` has no ceiling in Symfony.** `RetryableHttpClient` waits whatever delay the
response's `Retry-After` asks before replaying, and `max_delay` bounds only the delay the
strategy computes (`getDelayFromHeader()`, in 8.1 as in 8.2; the documentation says nothing
of it). A 429 asking for an hour holds the worker an hour and outlives any lock around the
call. The official extension point is the strategy (`RetryStrategyInterface`), and its
`shouldRetry()` reads the response headers: decorate every `<client>.retry_strategy` that
FrameworkBundle builds with one that refuses the replay when `Retry-After` exceeds the
client's `max_delay`, so the response reaches the caller as a refusal. A compiler pass
does it for every client, and fails the build on a client without `max_delay`:

```php
// RetryAfterBoundedStrategy implements RetryStrategyInterface ($inner, $maxDelayMs, $clock)
public function shouldRetry(AsyncContext $context, ?string $content, ?TransportExceptionInterface $e): ?bool
{
    $retry = $this->inner->shouldRetry($context, $content, $e);
    if (true !== $retry || null !== $e) {
        return $retry;
    }
    $asked = $this->askedDelayMs($context->getHeaders()['retry-after'][0] ?? null); // seconds or an HTTP date

    return null === $asked || $asked <= $this->maxDelayMs;
}

// BoundRetryAfterPass, added in Kernel::build()
foreach ($container->getDefinitions() as $id => $definition) {
    if (!str_ends_with($id, '.retry_strategy') || !$definition instanceof ChildDefinition
        || 'http_client.abstract_retry_strategy' !== $definition->getParent()) {
        continue;
    }
    $maxDelayMs = $definition->getArgument(3); // retry_failed.max_delay; 0 fails the build
    $container->register($id.'.retry_after_bounded', RetryAfterBoundedStrategy::class)
        ->setDecoratedService($id)
        ->setArguments([new Reference('.inner'), $maxDelayMs, new Reference('clock')]);
}
```

**`max_duration` bounds the whole request, not each attempt**: `AsyncContext::replaceRequest`
counts it from the first attempt and throws instead of starting a retry that finds it spent,
so a GET that answered slowly is never replayed. `timeout` (inactivity) is what applies per
attempt.

**A lock around a call lasts its worst case**, computed from the client's options and held
by a test that reads the config: per request, `max_duration + max_retries × max_delay`, the
waits counted outside by caution. A client whose worst case makes the lock too long lowers
its own `max_duration` or `max_retries`, never the retry itself.

**Do not re-implement** a retry loop on top: not with `RetryableHttpClient` inside the service, not with a hand-rolled `while`. Services inject the scoped client directly and let the DI layer own the retries:

```php
// OK: the scoped client handles the retry
public function __construct(private HttpClientInterface $httpClient) {}

public function estimate(array $data): array
{
    $response = $this->httpClient->request('POST', $url, ['json' => $data]);
    if (200 !== $response->getStatusCode()) {
        $this->logger->error('Upstream non-200', ['status' => $response->getStatusCode()]);
        throw new \RuntimeException('...');
    }
    return $response->toArray(false);
}
```

A case we hit (since fixed): a service wrapped `RetryableHttpClient` in its own `while` loop with a post-loop check that threw on `$retryCount === MAX_RETRIES`, so a third attempt returning 200 threw anyway. Result: six 500s in production.

Also worth knowing: HttpClient has an **anti-SSRF allow-list** (SF 8.1, to enable when a called URL depends on user input) and an **RFC 9111-compliant HTTP cache** (SF 7.4, relevant for cacheable upstream responses such as geodata or reference data).

**A streamed response is read by the client that made it.** `RetryableHttpClient` returns
an `AsyncResponse`, which only a client that decorates asynchronously accepts in
`stream()`: a controller that makes the request through a service's client and reads it
through another one dies on `Argument #2 must be Traversable|array, AsyncResponse given`,
a 500 on the endpoint. Every client inherits `retry_failed` from `default_options`,
`@http_client` included, so no client here is free of retries: the service exposes the
client it made the streamed request with, and the controller streams through that one.
The retry replays only a request that failed before its first byte; once chunks have
flowed, a failure reaches the reader. Only a functional test of the streamed route
catches a mismatch.

### Rate Limiter on public endpoints: `#[RateLimit]`

Endpoints that accept unauthenticated traffic, or that are cheap to fire en masse, must be rate-limited. The textbook cases: login, geodata/autocomplete, file upload, password reset, any public POST.

Since Symfony 8.1, the `#[RateLimit('limiter_name')]` attribute (method or class, repeatable) replaces manual `RateLimiterFactory` injection: the default key is the client IP (an IPv6 cut to its /64) and the path, the method left out, and the 429 with its `Retry-After` is automatic. The `X-RateLimit-*` headers come only with `exposeHeaders: true` (8.2), on every response, accepted ones included: never on a limiter guarding a login or a password reset, whose remaining attempts they would announce. Options: `methods:`, `key:` (an Expression, per user rather than per IP for instance), `tokens:`. Injecting `RateLimiterFactory` and calling `consume()->ensureAccepted()` is now only justified for key logic that cannot be expressed as an Expression. A key per user calls `current_user()` (8.2), never a `#[CurrentUser]` argument or a public controller method that exists only for the key.

**`#[RateLimit]` consumes on `kernel.controller`, before `#[IsGranted]`** (8.2), unless its key is a Closure or an Expression reading `args`: a request the voter denies still spends a token, so a limiter is sized on all the traffic reaching the route, refusals included. A `CompoundLimiter` stops at the first limiter that rejects: list them from the most specific to the most global.

**The login is bounded by the firewall's `login_throttling`**, not by `#[RateLimit]`, since no controller of ours handles it. Since 8.2 an unknown username costs one password hash too, so the throttling is what bounds the CPU of a credential-stuffing burst.

```yaml
# config/packages/rate_limiter.yaml
framework:
    rate_limiter:
        anonymous_api:
            policy: 'sliding_window'
            limit: 60
            interval: '1 minute'
        upload:
            policy: 'token_bucket'
            limit: 10
            rate: { interval: '1 minute', amount: 10 }
```

```php
#[RateLimit('anonymous_api')]
#[Route('/api/geodata', methods: ['GET'], format: 'json')]
public function geodata(#[MapQueryString] GeodataQuery $query): JsonResponse
{
    // the 429 and Retry-After are handled by the attribute
}
```

**A route open to both anonymous and logged-in users takes two attributes split by `if:`**
(8.2): the anonymous by IP, the members per user, with a larger quota. A request no
condition matches is not limited at all, so the two conditions cover every case, and
neither reads what the client sends (a header would let it pick its own limiter).

```php
#[RateLimit('anonymous_api', if: new Expression('!is_authenticated()'))]
#[RateLimit('user_api', key: new Expression('current_user().getUserIdentifier()'), if: new Expression('is_authenticated()'))]
```

For calendar quotas (monthly, or daily aligned on midnight), use `anchor_at` on a fixed window (SF 8.1). On the frontend, `handleSdkError` must treat 429 as a non-422 error (a user-side retry is fine).

Endpoints to rate-limit by default in a Symfony + React project:
- `POST /api/profile/save` and other authenticated mutations (a loose limit, 60/min/user, keyed on `current_user()`)
- `POST /api/*/upload` (a tight limit, 10/min)
- `GET /api/*/geodata` and external autocompletes (a loose limit, since a debounced frontend still calls them fast)
- Endpoints hitting a paid API (OpenAI, Hubspot forms…)

### Webhook component: the target pattern for inbound webhooks

Once a project accumulates 3+ different inbound webhooks (Webflow, Hubspot, Stripe, Mailjet…), migrate from bespoke controllers to the `symfony/webhook` component. Benefits: a uniform abstraction (`AbstractRequestParser` + `RemoteEvent` + `#[AsRemoteEventConsumer]`), async retry through the `remote_event` transport, standardised signature checking.

There is no built-in parser for Webflow, Hubspot or Stripe: you write your own. With only one or two webhooks, a bespoke controller stays acceptable, but the target convention in Symfony 8 is the component. Don't add a third custom webhook without evaluating the migration.

---

## Logging & Sentry

The Sentry Monolog handler is configured at the `ERROR` level (see `config/packages/sentry.yaml`). Lower levels do **not** reach Sentry.

| Level | Destination | Use for |
|---|---|---|
| `$logger->notice()` | Clever logs only | Debug info, traces |
| `$logger->warning()` | Clever logs only | Non-blocking anomaly (flaky upstream, retry) |
| `$logger->error()` | Clever logs + **Sentry** | Anything worth a human looking at |
| `$logger->critical()` | Clever logs + **Sentry** | Blocking error / data corruption |

**Symfony 8.2 logs the HTTP errors below 500 at `warning`**, no longer `error`: a 4xx no longer reaches Sentry nor triggers a `fingers_crossed` handler on `action_level: error`.

The `fingers_crossed` handler that mails a CRITICAL excludes the `mailer` channel (`channels: [ "!mailer" ]`): once triggered it passes everything through, so the SMTP transport's DEBUG shutdown lines, logged right after the alert is sent, went out in a second mail with no error in it.

The alert chain is `fingers_crossed` > `deduplication` > `whatfailuregroup` > `symfony_mailer`: an alert the SMTP refuses otherwise escapes `Logger::reset()`, which a Messenger worker calls after each message, and stops the worker (an SMTP outage, 10/12/2026). The `whatfailuregroup` sits right above the mailer, never at the top: it does not catch in `reset()`, only in `handleBatch()` and `close()`.

### A secret in a query string ends up in the logs

HttpClient logs every call at INFO with the full URL, query string included
(`$this->logger?->info(sprintf('Request: "%s %s"', $method, $url))` in `CurlHttpClient`). So an
upstream API that authenticates by a `key` or `token` **parameter** writes its own credential into
the application logs, and into Sentry's breadcrumbs. With a `fingers_crossed` handler those INFO
lines surface whenever anything else in the same request goes wrong, which on a flaky upstream is
exactly when it happens.

The contract belongs to the upstream, so the parameter usually cannot move to a header. Redact on the
way out instead, with a Monolog processor applied to every channel:

```php
#[AsMonologProcessor]
final class RedactQueryStringSecretsProcessor
{
    private const SENSITIVE = ['key', 'token', 'api_key', 'access_token', 'password'];

    public function __invoke(LogRecord $record): LogRecord
    {
        return $record->with(message: preg_replace(
            '/\b('.implode('|', self::SENSITIVE).')=[^&"\s]+/i',
            '$1=[REDACTED]',
            $record->message,
        ));
    }
}
```

For `/gap-code`: an API client passing a credential in `query` is a **Haute** finding when no
redaction processor exists in the project. Note that redaction protects the future only. A key
already written to the logs is exposed and has to be rotated with whoever issued it.

Version constraint: **sentry-symfony ≥ 5.12** starts the runtime context before the router and the firewall, which stops logs and breadcrumbs leaking between requests on persistent workers (FrankenPHP, RoadRunner). No effect under classic PHP-FPM, but the floor is free and prepares that mode.

**Moving to sentry-symfony 6** (sentry/sentry 5): the hub is gone, so `Sentry\Monolog\Handler`, the `sentry` Monolog handler type and every `HubInterface` argument stop working. Inject `Sentry\SentryBundle\Sentry` and call `configureIsolationScope()` where the code called `configureScope()`, register the handlers below, and `rm -rf var/cache/prod` before the first `cache:clear`: a container compiled under 5.x looks for `HubAdapter` and does not boot. Then `lint:container --env=prod`, since the Sentry configuration lives in `when@prod` and a removed option fails only there.

### What an event carries

Every project sends the same thing, so that a case is found the same way everywhere. What
leaves: the environment and the deployed commit, the account's numeric id, the ids the log
context names, the shape of the request body, `x-request-id` and the user agent, which names the browser of a
bug that only one has. What never leaves: an email,
an IP, a cookie, a body's values, a frame's variables, a query's parameters. A body or a
frame carries the IBAN, the name, the birth date of a form, and no pattern recognises them.

```yaml
# sentry.yaml, when@prod (sentry-symfony 6)
options:
    environment: '%env(SENTRY_ENVIRONMENT)%'          # else APP_ENV: preprod reads as prod
    release: '%env(SENTRY_ENVIRONMENT)%@%env(COMMIT_ID)%'
    before_send: App\Sentry\SentryBeforeSend         # redaction, then the payload shape
    data_collection:
        user_info: false                              # else the login email as user.id, and the IP
        cookies: { mode: off }
        http_headers: { mode: allowList, terms: ['x-request-id', 'user-agent'] }
        http_bodies: []
        stack_frame_variables: false
        database_query_data: false
        queues: false
services:
    Sentry\Monolog\ExceptionToSentryIssueHandler:  # a record with context['exception']: its trace and its context
        arguments: { $level: !php/enum Monolog\Level::Error }
    Sentry\Monolog\LogToSentryIssueHandler:        # every other record; it skips those carrying an exception
        arguments:
            $level: !php/enum Monolog\Level::Error
            $fillExtraContext: true                   # else the log context is dropped
# monolog.yaml, when@prod: one `type: service` handler for each, never `type: sentry`
```

- **The account by its id.** A `kernel.request` listener (`after: FirewallListeners::CLASSES`)
  sets `UserDataBag::createFromUserIdentifier((string) $user->getId())` on the scope, an
  admin account prefixed `admin:` since its id lives in another table, the impersonating
  account's id in the metadata. Sentry then counts the people an issue reaches, and
  `user.id:1234` lists everything one person met. The SDK keeps an id already set.
- **The record by its id** in the log context (`'investment_id' => $id`), never by an email
  or a name.
- **The body by its shape.** `before_send` reads the main request's payload and attaches it
  as a `payload` context: each key with its type, its length and whether it is empty
  (`iban: string(0)`, `birthDate: null`), the value only for the keys the project lists as
  harmless (an amount, a step, an enum code), and only at the first level of a JSON body,
  the only keys that are the DTOs' own: a form posts the same names for other things
  (`amount` on a payslip is a salary), and under a free `array` field the front writes its
  own (`userType`, under a diagnostic's raw answers, was a typed sentence). A secret (`password`, `_token`) leaves without its length. It shows which field
  broke a request without carrying what the field held.

### A log level describes the fault, not the retry around it

One failure, one event, logged by whoever knows what the fault is:

- **In an API client, a transient fault is a `warning`**: a timeout, a connection reset, a
  5xx, a 429, a 404 the upstream documents as transient (a read just after a write). The
  client logs it and throws a dedicated exception (`ExternalApiUnavailableException`), which
  says a retry can succeed. **A fault of our own request is an `error`**: a 400, 401, 403,
  422, data the upstream refuses. A retry would fail the same way.
- **The client is the only one to log it.** A service or a controller above it does not log
  the same fault again.
- **A Messenger handler never logs what it rethrows.** It lets a transient exception bubble,
  so Messenger retries, and wraps a permanent one in
  `UnrecoverableMessageHandlingException`, so it goes straight to the `failed` transport.
  Symfony logs the final rejection at CRITICAL (`SendFailedMessageForRetryListener`), which
  reaches Sentry and the alert mail. sentry-symfony's own Messenger listener is turned off
  (`messenger.enabled: false` in `sentry.yaml`), since it captured every rejection a second
  time; a listener on `WorkerMessageFailedEvent`, just above priority 100, puts the message
  class and the transport back as tags on the event that is kept.
- **A synchronous call that nothing replays has no rejection to report it**: the service
  that gives up logs an `error` itself, on top of the client's `warning`, since nothing else
  will report the final failure. « Catch upstream + log + swallow », below, is that case.
- The retry rate stays watched (the monitor's history, §16): a `warning` creates no Sentry
  event, so a flaky upstream is seen there, and its final failure still reaches Sentry.

Reference: Microsoft's transient-fault handling guidance, the Symfony Messenger
documentation, and sentry-symfony's Messenger and Monolog integrations.

### The `failed` transport is purged

It keeps a message until someone retries or removes it, and `messenger:failed:remove` takes
ids or `--all`, never an age. Schedule a purge by age (a `DELETE` on `messenger_messages`
where `queue_name` is the failure queue and `created_at` is older than the retention), next
to the monitor's own purge (§16).

### Globally ignored exceptions

`ignore_exceptions` in `sentry.yaml` filters out exceptions that aren't application bugs:

- `Symfony\Component\HttpKernel\Exception\NotFoundHttpException`: a 404 is "resource not found", not a bug. It stays in the Clever access logs if an audit is needed.
- Never `Symfony\Component\ErrorHandler\Error\FatalError`: with `register_error_handler: false`, a fatal error reaches Sentry only through the Monolog handler's critical log, and `ignore_exceptions` also filters the events that come from Monolog. `FatalErrorException` no longer exists.

To add a class to the ignore list, avoid broad categories (ignoring every `HttpException` would mask real bugs). Prefer the precise class.

### Catch upstream + log + swallow

The pattern for non-critical external APIs (Webflow, Hubspot, Airtable): catch, log at `error`, don't rethrow. The next cron will retry naturally. This is the synchronous case of the rule above: the client already logged a transient fault at `warning`, and the caller that gives up logs the `error`.

The exception goes under the `exception` key, the only one the Sentry handler reads to attach the stack trace: under `error` with `getMessage()`, Sentry receives a line of text and no trace. The record is named by its id, never by an email or a name: the log context leaves for Sentry and the host's log drain, where personal data has no business.

```php
try {
    $this->hubspotApi->updateContact($user->getEmail(), $data);
} catch (\Exception $e) {
    $this->logger->error('HubSpot updateContact failed', [
        'userId' => $user->getId(),
        'exception' => $e,
    ]);
    // swallow: don't block the user flow; the Monolog Sentry handler sends the event with its stack trace
}
```

---

## 7. Repository/

Holds **every** query tied to an entity. No separate Finder layer.

```php
class StepRepository extends ServiceEntityRepository
{
    public function findByUserAndVersion(User $user, string $version): array { /* ... */ }

    public function findByStepIdOrFail(string $stepId): Step
    {
        return $this->findOneBy(['stepId' => $stepId])
            ?? throw new NotFoundHttpException();
    }
}
```

### A query without `ORDER BY` has no order

Postgres returns rows in physical order, which changes as soon as a row is updated. Code
that folds a result set into a map keyed by something non-unique, where the last row wins,
therefore returns a different answer after an unrelated update, with nothing in the diff
to explain it. Whenever "the last one wins" is the intent, say which one is last: order
the query explicitly.

The direction is a `\SortDirection` case (PHP 8.6, `symfony/polyfill-php86` before it),
never `'ASC'` or `'DESC'`: ORM 3.7 deprecates the string in `orderBy()`, `addOrderBy()`,
`Expr\OrderBy` and `#[ORM\OrderBy]`, and `doctrine/deprecations` reports each deprecation
once per run, so the suite stays green over it. `findBy()` still takes the string.

### KnpPaginator puts its sort in front of yours

`OrderByWalker` does an `array_unshift` of the requested sort onto the query's existing
`ORDER BY` (`OrderByWalker.php`, the hint set by `sort`/`direction` or
`defaultSortFieldName`). Any boost ordering placed in the QueryBuilder, a
`isFeaturedFirst DESC` say, therefore ends up **behind** the user's sort and stops having
any visible effect.

When the ordering matters, give the repository the whole `ORDER BY`: the boost, the
requested field validated against an internal allow-list, and a tie-break on the id. The
controller then strips `sort` and `direction` from the query parameters so Knp adds
nothing, and `defaultSortFieldName` / `sortFieldAllowList` come off the `paginate()` call.
Stripping them also neutralises legacy sort parameters from old bookmarks, which
otherwise 500 on `InvalidValueException`.

Plain table pagination with no boost keeps the Knp sort, which is what it is good at.

### The inverse side of a `OneToOne` is always eager

`#[ORM\OneToOne(mappedBy: '...')]`, the side without the foreign key, cannot be made
lazy. Doctrine says so in its own code: "to-one inverse sides can not be lazy"
(`BasicEntityPersister`). It has to run the query to know whether the association is
null, so hydrating the owner entity emits one `SELECT` per row **even when the code never
calls the getter**. On a list endpoint that is an N+1 nothing in the controller reveals.

For a read-only list that does not need whole entities, hydrate partially:

```php
$qb->select('f.id AS id', 'f.name AS name')->getArrayResult();
```

No entity hydrated, no eager load. Keep the security joins and the 404 checks.

To prove an endpoint does not emit a query, count them: `$client->enableProfiler()`, then
`getContainer()->get('doctrine.debug_data_holder')->reset()` right before the request (the
DAMA transaction makes the profiler accumulate the fixtures' queries too), then filter
`$profile->getCollector('db')->getQueries()`.

---

## 8. Entity/

- **`Timestampable` trait** on every business entity: `DateTimeImmutable` throughout (no mutable `DateTime`, whose DBAL types are deprecated since 4.6)
- **TypedFieldMapper** (Doctrine ORM 3.x): the column type is inferred from the PHP type. No explicit `type:` needed when the property is typed:

```php
// Doctrine ORM 3.x: the type is inferred from the PHP type
#[ORM\Column]
private \DateTimeImmutable $createdAt;

#[ORM\Column]
private string $title;

// An explicit type only when the PHP type isn't enough (text vs string)
#[ORM\Column(type: 'text')]
private string $description;
```

- **Native lazy objects**: with doctrine-bundle 3.x this is the **only** mode, nothing to enable, and the `enable_native_lazy_objects` option is deprecated (bundle 3.1): remove it from the config if it is still there. ORM 4 will make them mandatory.
- **Single-column indexes**: `#[ORM\Column(index: true)]` (ORM 3.5+) instead of a class-level `#[ORM\Index]`
- **Doctrine enums**: `#[ORM\Column(enumType: MyEnum::class)]`
- **`createFromFormat` always starts with `!`**: without it, the fields the format does not
  cover are filled from **now**, the current day included. `createFromFormat('Y-m', '2026-02')`
  run on a 30th produces 30 February, which PHP rolls over to 2 March. A month stored that
  way is the wrong month, silently, and only for records created late in a month. Write
  `createFromFormat('!Y-m', $value)`, which anchors everything else at zero.
- **Simple computed getters**: fine as long as they only depend on `$this` (`isExpired()`, `getFullName()`)
- Logic that depends on other entities or services goes in Domain/

### PostgreSQL version and `server_version`

Target PostgreSQL version: **19** (19.0 on CleverCloud since 26 November 2026, for a new dedicated add-on or a migration; 18.7 stays Clever's default), floor **17**. Clever never upgrades an existing add-on on its own, and PG 14 is past its end of life. An add-on still on 15 or 16 is a gap for `/gap-code` to raise, the upgrade on Clever being cheap. **Before migrating an add-on to 18**, drop or `ALTER CONSTRAINT ... INHERIT` every `NOT NULL NO INHERIT` constraint on a partitioned table: Clever's migration fails and rolls back on one. An in-place update to 18.7 / 17.12 asks for reindexing the suspect GIN indexes, the GiST ones on `gist_trgm_ops` and the B-tree ones on a `bpchar` without length (read the release notes); a Clever migration recreates the indexes, so it needs none of that.

**Before migrating an add-on to 19**: JIT is off by default, so a heavy analytical query that relied on it runs `SET jit = on`; `standard_conforming_strings` is always on, so a dump taken with it off no longer loads; an explicit `max_locks_per_transaction` gives half its former capacity (the default went from 64 to 128); TimescaleDB and RUM stop at 18.

**On 18, a delete refused by `ON DELETE RESTRICT` raises SQLSTATE 23001**, `restrict_violation`, no longer 23503. The change is an upstream commit the 18 release notes do not mention. `NO ACTION`, Doctrine's default when `onDelete` is left out, and an insert or update on the child row still raise 23503: only a foreign key declared `onDelete: 'RESTRICT'` changes. Below 4.5.1, DBAL maps 23503 alone to `ForeignKeyConstraintViolationException`, so the refusal reaches the code as a bare `DriverException`, and a `catch` written for the foreign key misses it: the user gets a 500 where the controller meant to answer « still in use ». **DBAL floor: 4.5.1**, which maps 23001 too. A project still carrying the driver middleware that converted it drops it, and keeps the functional test that deletes a referenced row.

**`server_version` in doctrine.yaml declares the server's REAL version, never an aspiration.** Doctrine picks platform features from it, so declaring higher than the server makes it emit SQL the server does not know. The config is a claim: the audit verifies with `SELECT version()` on the instance (read-only `psql`, §19 « SQL in production »), which is also how a prod quietly running an EOL major gets caught. Seen: a config claiming 16.0 over a 14.9 server, and 13.0 over a 15.7.

### Id generation on Postgres: `IDENTITY`, explicitly

```php
#[ORM\Id]
#[ORM\GeneratedValue(strategy: 'IDENTITY')]
#[ORM\Column]
private ?int $id = null;
```

Doctrine says it in its own deprecation message: SEQUENCE was the recommendation for
DBAL 3, IDENTITY is the one from DBAL 4 on, and the `identity_generation_preferences`
that forced SEQUENCE is meant to be removed after the upgrade. On DBAL 4 the platform
emits `GENERATED BY DEFAULT AS IDENTITY`, a real identity column, so the old objection
that IDENTITY meant `SERIAL` no longer holds.

Declare the strategy on the entity rather than relying on the default: with no explicit
value, Doctrine warns that "relying on non-optimal defaults for ID generation is
deprecated".

A project still carrying `PostgreSQLPlatform: sequence` in `doctrine.yaml` after moving
to DBAL 4 is a `/gap-code` finding, at Moyenne priority. The divergence is defensible,
SEQUENCE hands you the id before the flush and lets inserts batch, but it has to be a
decision written down, not a leftover. Converting an existing schema is a real migration
with a cutover, not a config edit.

---

## 9. EventListener/

For automatic actions triggered by the framework, not by business code:

- **Login**: track the last connection
- **Maintenance**: block requests while the site is in maintenance
- **Analytics**: log page views

Don't use it for business logic. If it is a rule ("when X happens, do Y"), it belongs in Domain/ or Service/.

---

## 10. Twig/

Twig extensions are **display only**. Format a department, a category, an emoji.

No business logic and no queries in there. If it is a calculation, it belongs in Domain/. The Twig extension only calls Domain and returns the formatted result.

A logout form uses `logout_button()` or the fields of `logout_form()` (8.2), and an island receives `logout_form()`: never a hand-written `csrf_token('logout')`.

Use the `#[AsTwigFunction]` / `#[AsTwigFilter]` attributes instead of `AbstractExtension` + `getFunctions()`/`getFilters()`. The benefit: **lazy loading** (the class is only instantiated when the function or filter is used).

```php
class AppExtension
{
    #[AsTwigFunction('formatDepartment')]
    public function formatDepartment(string $id): string { ... }

    #[AsTwigFilter('unslug')]
    public function unslug(string $text): string { ... }

    #[AsTwigTest('expired')]
    public function isExpired(\DateTimeImmutable $date): bool { ... }
}
```

Version constraint: **Twig ≥ 3.32.1** is mandatory, a security floor (the advisories: `watch.md`). Twig 4 is in beta, don't get ahead of it.

### Icons: `symfony/ux-icons`, never an inline `<svg>`

```twig
{{ ux_icon('lucide:arrow-left', {class: 'h-4 w-4'}) }}
{# or the component syntax #}
<twig:ux:icon name="lucide:arrow-left" class="h-4 w-4" />
```

**Lock the icons into the repository**: `bin/console ux:icons:lock` writes every icon the
templates name into `assets/icons/`, and `ux:icons:import lucide:<name>` adds one whose name
is built at runtime, which the lock cannot see. On demand, icons are fetched from Iconify: a
test suite that mocks every HTTP client (§13) then renders none of them, and a cold CI cache
turns every page with an icon into a 500. **Target: 3.x.** A project still on 2.x is a `/gap-code` finding,
and until it migrates it needs at least 2.36.1 (June 2026), which sanitises the SVG
Iconify returns.

Gotcha when asserting on an icon in a test: Iconify returns a normalised combined path,
not the source shape. Assert on the rendered `d` attribute or simply on the presence of
an `<svg>`.

---

## 11. Command/

Commands are orchestrators, like controllers. Same rules: Domain + Service + Api directly, EntityManager for simple CRUD, extraction into Service/ when it repeats.

`#[AsCommand]` is **mandatory** (Symfony 8.0 removed `getDefaultName()`/`getDefaultDescription()`).

Use the **invokable** pattern: no `extends Command`, no `execute()`, no `parent::__construct()`. The logic goes in `__invoke()`, and arguments and options are `#[Argument]`/`#[Option]` attributes on the parameters.

> `Command` is still imported for the `SUCCESS`/`FAILURE` constants: that is its only use.

```php
#[AsCommand(name: 'app:my-command', description: 'Does something')]
class MyCommand
{
    public function __construct(
        private readonly MyService $service,
    ) {}

    public function __invoke(SymfonyStyle $io, #[Option] bool $dryRun = false): int
    {
        // ...
        return Command::SUCCESS;
    }
}
```

### Enums in arguments

PHP enums are supported natively as an argument or option type, and a list of them as a variadic `Enum ...$values` (8.2), never `explode()` and `tryFrom()`:

```php
public function __invoke(
    SymfonyStyle $io,
    #[Argument(description: 'Export format')] ExportFormat $format,
): int { /* ... */ }
```

### Complex commands: `#[MapInput]`

When a command has many arguments and options, group them into a DTO with `#[MapInput]`:

```php
class CreateUserInput
{
    #[Argument(description: 'The username')]
    public string $username;

    #[Option(description: 'Activate immediately')]
    public bool $activate = false;
}

#[AsCommand(name: 'app:create-user')]
class CreateUserCommand
{
    public function __invoke(SymfonyStyle $io, #[MapInput] CreateUserInput $input): int
    {
        // $input->username, $input->activate
        return Command::SUCCESS;
    }
}
```

### Value resolvers in the console (SF 8.1)

The controller resolvers work in `__invoke()`: `#[Argument, MapEntity] User $user` (automatic lookup plus a clean error when it isn't found), `#[Option, MapDateTime(format: 'Y-m-d')]`, and service injection straight as a parameter (`#[Autowire]`, `#[Target]`). `#[AsCommand]` also goes on **methods**, to group several small related commands into one class with shared dependencies.

**What stays in a Command**: the progress bar, DB retry/reconnect, batch sizing, log orchestration, CLI argument handling.

**What moves to Service/**: parsing and scraping, business rules, complex persistence, sending notifications. A Command carrying more than roughly 100 lines of business logic is a signal to extract.

---

## 12. Factory/

For when creating an entity needs more than a plain `new`: initialising relations, computed defaults, cascading creation.

For a plain `new Entity()` with a few setters, no Factory needed.

---

## 13. Testing

The standard stack, shared by every Symfony + React project. No "light" for some and "heavy" for others: the same thing everywhere. A solo developer on critical platforms (money, PII, government audit) needs the net at its maximum and uniform.

Reference versions, from the watch of 26 December 2026 (the header of this file and of
`react/react-guidelines.md`): PHPUnit 13.5 (≥ 13.4.4), ParaTest ≥ 7.26 (7.31 published,
which requires PHPUnit `^13.5.1`), dama/doctrine-test-bundle 8.8, Foundry 2.18 (≥ 2.10.3),
Eris 1.4, Playwright 1.66, `@axe-core/playwright` 4.14, Vitest 5.1 (≥ 5.0.5), MSW 3.0. Testing Library, read on npm
the same day: `@testing-library/react` 16.3, `@testing-library/user-event` 14.6,
`@testing-library/jest-dom` 8.0 (Vitest 5 only), `@testing-library/dom` 10.4.
### The pyramid

| Layer | Tool | Role | Speed |
|---|---|---|---|
| Unit | **PHPUnit** + pure Domain | calculators, enums, value objects, no DB | very fast |
| Property-based | **Eris** on Domain money math | amount computers, discount appliers, fees | fast |
| Integration | **PHPUnit** + a transactional DB (DAMA bundle) | services orchestrating Doctrine, repositories, listeners | fast |
| Functional | **PHPUnit** `WebTestCase` + `KernelBrowser` | the HTTP contract of the API endpoints | medium |
| E2E | **Playwright** + **`@axe-core/playwright`** | multi-page user journeys, a11y | slow |
| Contract drift | the types target, then `git diff --exit-code openapi.yaml assets/lib/api/`, in CI | rejects a PR that drifts the front/back contract | instant |

Every layer runs on **every PR**. Mutation testing does not: Infection runs on demand on one `src/` folder, the one a change or an audit points at, its coverage from pcov switched on for that run only. Measured on one project, 211 mutants in 30 s, and outside a declarative payload sent as is to an API (excluded by `global-ignore`) its survivors were real gaps: a `continue` turned into `break`, an untested bound.

### When not to test

- getters/setters, one-to-one mappers, Doctrine passthrough wrappers
- pure configuration (classes that only expose env vars)
- dead or deprecated code on its way out

Write a test because the code's complexity justifies it, not because you happen to be in the file. If a service orchestrates six others with a lot of plumbing, that usually means it should be split up, not that it needs a test mocking everything.

### Foundry: test factories

The modern Symfony standard for building test entities. It replaces hand-written fixtures and the repeated `$entity = new Entity(); $entity->setX(...);` in `setUp()`.

```bash
composer require --dev zenstruck/foundry
```

Since Foundry 2.9, the `Factories` / `ResetDatabase` traits are **deprecated**: wire the PHPUnit extension instead (nothing left to declare in the test cases):

```xml
<!-- phpunit.xml.dist -->
<extensions>
    <bootstrap class="Zenstruck\Foundry\PHPUnit\FoundryExtension">
        <parameter name="enabled-auto-reset" value="true"/>
    </bootstrap>
</extensions>
```

```php
use Zenstruck\Foundry\Persistence\PersistentObjectFactory;

final class InvestmentFactory extends PersistentObjectFactory
{
    public static function class(): string { return Investment::class; }

    protected function defaults(): array
    {
        return [
            'relatedUser' => UserFactory::new(),
            'amount' => self::faker()->numberBetween(100, 10_000),
            'shares' => self::faker()->numberBetween(1, 100),
            'fund' => Fund::FUND_A_TECH_ID,
            'status' => InvestmentStatus::STATUS_IDENTITY,
            'createdAt' => new \DateTimeImmutable(),
        ];
    }
}

// In a test:
$investment = InvestmentFactory::createOne(['amount' => 5000, 'status' => InvestmentStatus::STATUS_PAYMENT]);
$batch = InvestmentFactory::createMany(10, ['fund' => Fund::FUND_B_TECH_ID]);
```

One factory per critical entity. The other, passthrough entities can stay on a direct `new Entity()`.

Version constraint: **Foundry ≥ 2.10.3**. The 2.10.2 and 2.10.3 patches (July 2026) fix real persistence bugs: persist deferred until the object graph is fully instantiated, and Doctrine events on nested entities.

### DAMA Doctrine Test Bundle: automatic transactional rollback

`dama/doctrine-test-bundle` wraps **every test** in a transaction and rolls back at tearDown. No more hand-written `DatabaseTransactionTestCase`, no more wiping between tests, and the suite runs five times faster.

```bash
composer require --dev dama/doctrine-test-bundle
```

`config/bundles.php`:

```php
return [
    // …
    DAMA\DoctrineTestBundle\DAMADoctrineTestBundle::class => ['test' => true],
];
```

`phpunit.xml.dist`:

```xml
<extensions>
    <bootstrap class="DAMA\DoctrineTestBundle\PHPUnit\PHPUnitExtension"/>
</extensions>
```

Every `KernelTestCase` / `WebTestCase` inherits the rollback automatically. `#[SkipDatabaseRollback]` (dama 8.5+) disables the rollback on a test that genuinely has to commit.

PHPUnit constraint: `^13.4.4`. 13.4.0 to 13.4.3 run PHPT tests with coverage in a fixed-name `/tmp/phpunit-phpt` directory that another local user can plant code in (the advisory: `watch.md`). ParaTest ≥ 7.26 requires PHPUnit `^13.4`, so the CI's ParaTest (below) settles the minor: `^12.5` (bugfixes until 5 February 2027) only holds with an older ParaTest. dama ≥ 8.7 supports PHPUnit 13 officially. PHPUnit 12+ accepts attributes only, no doc-comment annotations. From 13.3, `--cache-result`/`--do-not-cache-result` are deprecated in favour of `--record-test-run-history`/`--do-not-record-test-run-history`.

### Unit example: a Domain calculator

```php
public function testCalculateScores(): void
{
    $calculator = new ScoreCalculator();
    $scores = $calculator->calculate(['1' => 'B', '2' => 'C']);
    $this->assertSame(50, $scores[0]['score']);
}
```

### Property-based example: money math (Eris)

Testing an amount computer by hand misses the edge cases (tiers, rounding, accumulation). Eris throws hundreds of random inputs at it and asserts **invariants**.

```bash
composer require --dev giorgiosironi/eris
```

Constraint: `^1.3` (PHPUnit 12/13 support; the `regex()` generator requires `ilario-pierbattista/reverse-regex`). Below 1.2, `choose()` on a range wider than `mt_getrandmax()` generated only part of its integers, so a property over large amounts never saw the rest.

```php
use Eris\Generator;
use Eris\TestTrait;

final class InvestmentAmountComputerPropertyTest extends TestCase
{
    use TestTrait;

    public function testTotalAmountIsAlwaysAtLeastSharesPrice(): void
    {
        $this->forAll(
            Generator\choose(1, 1000),                  // shares
            Generator\elements('FUND_A', 'FUND_B'),
            Generator\bool(),                           // taxDeduction
        )->then(function (int $shares, string $fund, bool $taxDeduction): void {
            $computer = new InvestmentAmountComputer(/* deps */);
            $result = $computer->compute($shares, $fund, $taxDeduction);

            // Invariant: the total can never fall below the nominal price of the shares
            $this->assertGreaterThanOrEqual(
                $shares * SharePrice::nominal($fund),
                $result->totalAmount,
            );
        });
    }
}
```

Target: the **five to ten money-calculation services**, not the whole codebase.

For time-based rules (`"-18 years"`, deadlines), the date comparison constraints are clock-aware in Symfony 8.1: inject a `MockClock` into the test instead of computing dates relative to `now()`.

### Integration example: a repository or listener hitting the DB

With DAMA active, there is no boilerplate left. Extend `KernelTestCase` directly:
```php
final class InvestmentRepositoryTest extends KernelTestCase
{
    public function testFindActiveByUserExcludesArchived(): void
    {
        $user = UserFactory::createOne();
        InvestmentFactory::createOne(['relatedUser' => $user, 'status' => InvestmentStatus::STATUS_VALIDATED]);
        InvestmentFactory::createOne(['relatedUser' => $user, 'status' => InvestmentStatus::STATUS_ARCHIVED]);

        $repo = self::getContainer()->get(InvestmentRepository::class);
        $active = $repo->findActiveByUser($user);

        $this->assertCount(1, $active);
    }
}
```

### Functional example: an endpoint contract test

```php
final class ValidateSharesTest extends WebTestCase
{
    public function testValidPayloadCreatesInvestmentInIdentityStatus(): void
    {
        $user = UserFactory::createOne();
        $client = self::createClient();
        $client->loginUser($user->_real());

        $client->request('POST', '/tunnel/validate/shares',
            server: ['CONTENT_TYPE' => 'application/json'],
            content: json_encode(['shares' => 5, 'fund' => 'FUND_B', 'taxDeduction' => true]),
        );

        self::assertSame(200, $client->getResponse()->getStatusCode());
        $investment = self::getContainer()->get(InvestmentRepository::class)
            ->findOneBy(['relatedUser' => $user->_real()]);
        self::assertSame(InvestmentStatus::STATUS_IDENTITY, $investment?->getStatus());
    }
}
```

**A refusal is asserted on the field it refuses.** `assertResponseStatusCodeSame(422)` alone
passes for any 422: a payload refused for another reason, a field the fixture forgot or a property
renamed, keeps the test green while the rule it claims to cover is gone. Assert the
`propertyPath` of the violation (one shared helper reading `violations` keeps it to a
line), and give the refusal its accepted twin: the same payload with that one field fixed,
answering 2xx. One form's tests refused four payloads and never created a valid record.

**An assertion of absence comes with the response status and a positive control.** « The
button is not on the page » also holds for an error page. And an absence the code can
never produce proves nothing: one test checked that a name was not followed by « Autres »,
when the mapper always writes « Situation : » right after the name. Assert the status,
then assert in the same test that the text does appear when the condition holds, or count
the occurrences (`assertSame(1, substr_count(…))`) instead of asserting a string absent.

### Functional test of an asynchronous flow

A route that dispatches to the `async` transport is tested through to its handler with
`MessengerAssertionsTrait` (8.2, in `KernelTestCase` and so in `WebTestCase`), on an
`in-memory://` transport under `when@test`:

```php
$client->jsonRequest('POST', '/api/exports', ['year' => 2026]);
self::assertQueuedMessageCount(1, 'async', GenerateExport::class);

static::consumeQueuedMessages('async'); // a real worker, with the app's bus and listeners
ExportFactory::assert()->count(1);
```

Retries do not wait for their delay, and a handler that keeps failing throws its last
exception into the test. Before 8.2, a worker built by hand turned that failure into an
event, and the test stayed green over a broken handler.

### Functional test of a `StreamedResponse` (SSE)

Two things behave differently from an ordinary response.

**Reading the body.** The test client already runs the callback during
`$client->request()`, so a later `sendContent()` is a no-op and an `ob_start()` around it
captures nothing. `getContent()` on the `StreamedResponse` returns `false`. What was
actually emitted is in the BrowserKit response: read
`$client->getInternalResponse()->getContent()`. No output buffering to manage.

**Mocking the upstream.** `stream()` has to be called on the client that produced the
response, or it throws "Response not created by this client". So wire the **same shared
mock instance** in `config/services_test.yaml`, both on the upstream service's streaming
client and on the controller's own client. The mock returns a `MockResponse` whose body is
a `\Generator<string>` of `data: {...}\n\n` chunks for the controller to reparse.

Worth the effort: a streamed endpoint is exactly where a 500 hides, since the E2E journey
usually stops before it and the response is non-deterministic.

### E2E with Playwright

```bash
pnpm add -D @playwright/test @axe-core/playwright
pnpm exec playwright install --with-deps chromium
```

The only choices in `playwright.config.ts` you can't guess:

- **One database per worker, then four workers.** A shared database makes parallel specs
  non-deterministic, so each worker gets its own: a fixture sets an `X-E2E-Worker` header
  (Playwright's `parallelIndex`, which a worker restarted after a failure keeps) on every
  request, and a Doctrine middleware, registered in the dev and test config only and only
  when the E2E runs offline, points the connection at `<database>_w<n>`. Sessions, rate
  limiters and locks live in the database, so they follow. `bin/ci-local` creates the
  databases and passes `--workers=4`; the config keeps `workers: 1` and
  `fullyParallel: false`, so the tests of one file stay on one worker, in order.
- **`reducedMotion: 'reduce'`** for the whole suite, and the app honours it: a delay
  written for an animation drops to zero, and a test that checks the animation sets
  `no-preference` back for itself.
- **No fixed wait.** Time-driven UI (a fake calculation, a countdown) runs on
  `page.clock`, not on a `waitForTimeout`.
- **Three projects**: a `setup` that seeds every worker's database and authenticates on
  each, saving one `storageState` per worker (`user-<n>.json`); a public project for the
  specs that need no auth; and an authenticated project declaring `dependencies: ['setup']`,
  whose fixture swaps in the `storageState` of its worker.
- `trace: 'on-first-retry'` and `screenshot: 'only-on-failure'`, otherwise a CI failure can't be diagnosed.
- **Retries hide nothing**: `retries: process.env.CI ? 2 : 0` with
  `failOnFlakyTests: !!process.env.CI`, so a test that passes only on a retry fails the run
  and is named in the report, as `agent/long-running-checks.md` asks. A spec whose first
  attempt changed what a retry would start from (an account created, a single-use link
  consumed, a password changed) sets `test.describe.configure({retries: 0})`: its retry
  would fail for another reason, or pass on a state the test never meant to check.
- **`forbidOnly: true`**, everywhere and not only in CI: a forgotten `.only` once reduced a
  suite to one test under a green local CI.

**The seed command** (`app:e2e:seed`) is idempotent, wipes then inserts, prefixes its rows with `__e2e__` so they stay isolable, and depends on no external API.

**One journey per page, not one test per check.** Each test pays a page load and often a
login: a page's checks run in one journey, with `expect.soft` around each audit or
independent check so one failure does not hide the next. An E2E that only repeats what a
functional test or a Vitest case already proves goes; keep the ones only a browser can
prove (an island's behaviour, focus, a multi-page flow, an audit of the rendered page).
Measured on one project: 94 specs down to 51, 1 min 40 to 49 s, with no check lost.

**Accessibility is checked inside the spec**, not in a separate pass: a violation fails the
test. One project helper runs it, strict:

- **No tag filter**: every rule axe enables, so WCAG 2.0, 2.1 and 2.2 A and AA plus the best
  practices (one `<main>`, a heading order without jumps). A tag filter on WCAG 2.2 A and AA
  is the floor.
- **`target-size` turned on** (WCAG 2.5.8), which axe leaves off by default. Through
  `options()` before any `withTags()`, which `options()` would erase; a helper that lets a
  page disable a rule adds it to the same rules object, since `disableRules()` replaced it
  and switched `target-size` off again.
- **The incomplete results fail too** when axe could not read a colour (`colorParse`):
  contrast is then not measured at all, and Tailwind's `oklch(L 0 none)` greys passed while
  too light.
- **Animations settled first**, the finite ones: axe measures contrast on the colour of the
  instant, and a page mid-fade passed or failed depending on the run.
- **A soft mode** for a journey that chains checks, and a rule disabled at the call carries
  its reason in a comment (a bundle's markup, such as EasyAdmin's layout).
- **No `color-contrast` in the back office** (the `admin` firewall, EasyAdmin and its third-party
  components): their colours move with every bump of a tool only the team uses, while every
  other rule still runs there and contrast still runs on the public pages.

```ts
const {violations, incomplete} = await new AxeBuilder({page})
    .options({rules: {'target-size': {enabled: true}}})
    .exclude('.sf-toolbar')
    .analyze();
expect(violations).toEqual([]);
expect(incomplete.flatMap(({nodes}) => nodes)
    .filter((node) => node.any.some((check) => check.data?.messageKey === 'colorParse'))).toEqual([]);
```

Keep `@axe-core/playwright` at `^4.14`: every bump of the axe engine surfaces new violations, to be handled at the bump rather than ignored.

**A page is asserted to render cleanly, not to answer under 500.** One helper,
`assertRendersCleanly(page, path, content)`: no redirect (`page.goto` follows it and hands
back the last response), the exact status, an element only that page renders, and no
console error. Under the old « less than 500 », an error page, a 404 and a redirect to
the login page all passed.

**The E2E server hashes passwords at the test cost.** Under `framework.test`, Symfony 8.2
takes the lowest hasher cost by itself; an E2E server running in another environment,
without `framework.test`, sets the same costs in its own config. At the production cost (bcrypt 13) one hash took 490 ms of a core, 90 % of the
server time of a request that creates an account, and under a loaded local CI it missed a
5 s assertion; at the test cost, the median of that request went from 1.02 s to 0.18 s
under the same load.

**Never call an external integration from an E2E**, same constraints as in `tests/`. Three ways: empty key environment variables so the services fall into their no-op branch, a service override in the `e2e` environment config, or an injected `MockHttpClient`.

### Logging in from a browser agent, in dev and e2e only

`/live-test` walks the feature in a real browser, and a page behind a login, a role or a
captcha is where that walk stops: the agent falls back on functional tests and the
screen never gets looked at. Give it a way in.

- **A login link per role.** Symfony's `login_link` authenticator, declared under
  `when@dev:` and `when@e2e:` in `security.yaml` (`check_route`, `signature_properties:
  ['id']`), plus a command that exists only there and prints a link for a seeded user of the
  requested role. `e2e` is where a worktree's live test runs, on its own seeded database;
  production and preprod never load it:

    ```php
    #[When(env: 'dev')]
    #[When(env: 'e2e')]
    #[AsCommand(name: 'app:dev:login', description: 'Prints a one-click login link for a seeded user')]
    final class DevLoginCommand
    {
        public function __construct(
            private readonly UserRepository $users,
            // The autowired interface picks its firewall from the current request,
            // and a console command has none: name the firewall's handler instead.
            #[Autowire(service: 'security.authenticator.login_link_handler.main')]
            private readonly LoginLinkHandlerInterface $loginLinkHandler,
        ) {}

        public function __invoke(SymfonyStyle $io, #[Argument] string $role = 'ROLE_USER'): int
        {
            $user = $this->users->findOneSeededWithRole($role); // an `__e2e__` user from app:e2e:seed
            $io->writeln($this->loginLinkHandler->createLoginLink($user)->getUrl());

            return Command::SUCCESS;
        }
    }
    ```

  With no request to take the host from, the link is built on `framework.router.default_uri`:
  set it to the local server's URL in dev, and pass `DEFAULT_URI=<url>` in front of the
  command for an e2e server on another port. A second authenticator on the firewall breaks
  every `Security::login()` that does not name its own: a guard test keeps them named.
- **Turnstile's test keys in dev**: site key `1x00000000000000000000AA`, secret
  `1x0000000000000000000000000000000AA`. They always pass and work on `localhost`.
- A third-party step with no test mode (a Typeform token, a real payment) stays out of the
  walk: `/live-test` names it as unverified.

A project behind a login with none of this is a gap for `/gap-code`.

### Contract drift: the OpenAPI diff in CI

The frontend SDK is generated from `openapi.yaml` (Nelmio) through `pnpm types`. If the backend runtime drifts from the checked-in dump, the frontend breaks silently. A free CI gate:

```bash
pnpm types
git diff --exit-code openapi.yaml assets/lib/api/
```

**In CI, call `pnpm types`, never recopy its commands.** The generator formats what it writes when the project commits formatted code (`output.postProcess` of `openapi-ts.config.ts`). A workflow that inlines the dump and calls another formatter, or none, drops that step: the format check then fails on files nobody wrote, and the drift gate right after compares formatted committed code with unformatted output. The CI stays red on every commit, for a reason that has nothing to do with the commit.

Since 8.2 the error bodies `SerializerErrorRenderer` renders are served as `application/problem+json`: a functional test asserting an error's content type expects it, and so does the `openapi.yaml` description of the error responses.

On top of that, [oasdiff](https://github.com/oasdiff/oasdiff) (a GitHub Action) classifies the `openapi.yaml` diff as breaking or non-breaking: `git diff` says there is drift, oasdiff says whether it breaks the contract.

### Mandatory safeguard: `tests/bootstrap.php` refuses remote databases

A test accidentally pointed at the staging or production DB wipes everything. Useful paranoia: at boot, if the URL smells remote, `exit 1` before PHPUnit even starts.

```php
foreach (['DATABASE_URL', 'GEO_DATABASE_URL' /* every connection */] as $variable) {
    $url = (string) ($_SERVER[$variable] ?? $_ENV[$variable] ?? '');
    $host = parse_url($url, \PHP_URL_HOST);
    $read = strtolower(\is_string($host) && '' !== $host ? $host : $url); // no host: the whole URL
    foreach (['clever-cloud', 'production', '.rds.amazonaws.com', /* project-specific patterns */] as $needle) {
        if (str_contains($read, $needle)) {
            fwrite(\STDERR, "Refusing to run tests: $variable looks remote ($needle)\n");
            exit(1);
        }
    }
}

// Second guard: Foundry's reset drops the schema, so the name must say « test ».
$url = (string) ($_SERVER['DATABASE_URL'] ?? '');
$name = trim((string) parse_url($url, \PHP_URL_PATH), '/');
if (!str_starts_with($url, 'sqlite') && !str_contains($name, 'test')) {
    fwrite(\STDERR, "Refusing to run tests: database name \"$name\" does not contain \"test\"\n");
    exit(1);
}
```

- **Every connection**, not only `DATABASE_URL`: a second connection that nothing redefines
  in test reaches whatever `.env` names.
- **The pattern is looked for in the host**, the whole URL when it has none: `bin/ci-local`
  names its throwaway database after the branch, and a `fix/preprod-…` branch gave a local
  database the guard refused. The guard has its own test.
- **The name must contain « test »**: a `DATABASE_URL` pointing at the dev database by
  mistake would have its schema dropped by Foundry's reset.

### Mocking external APIs with `MockHttpClient`

A test run must never touch an external API (HubSpot, Slack, third-party webhooks). The pattern: replace the `HttpClientInterface` injected into each API wrapper with a `MockHttpClient` returning `200 {}` for everything.

Declare it in `config/services_test.yaml`, which MicroKernelTrait loads **after** `config/services.yaml`: so `config/packages/test/services.yaml` is **not** enough, a trap that cost three attempts.

```yaml
services:
    test.mock_http_client:
        class: App\Test\TestMockHttpClient  # wraps MockHttpClient with a factory returning '{}'

    App\Api\HubspotApi:
        autowire: false
        arguments:
            $httpClient: '@test.mock_http_client'
            # plus every other __construct arg, because autowire: false
```

For clients that don't go through `HttpClientInterface` (the Google SDK, say), mock at service level in the `setUp()` of the test concerned.

`#[UseRecord]` (8.2, `symfony/phpunit-bridge`) replays recorded responses, but only for clients built on `http_client.transport`, which the per-service `MockHttpClient` above bypasses. It is kept for a read-only call whose response shape is what the test checks, recorded against a sandbox or a public API: a write, or a response carrying personal data, stays a hand-written `MockResponse`, since recording calls the live API and the redactor masks credentials only.

### Safety net first, before a big refactor

Before refactoring a large, fragile component (over 500 lines, many branches, no tests), first write the tests that pin its **current** visible behaviour: happy path, error cases, business guards. Refactor **afterwards**, keeping the suite green.

That goes double for anything on a payment or subscription path: a silent regression costs revenue.

### CI: orchestrating the pyramid

**`bin/ci-local` is the gate before any merge; the hosted CI is a light safety net.** A
hosted run is billed per job and per started minute, so a workflow fired on every push of
every branch, eight jobs each, emptied a private organisation's free Actions allowance in
two days once agents pushed dozens of branches in parallel. The full check runs on the
developer's machine, where it is free and faster (no install per job); the hosted CI runs
the fast jobs once per pull request and the E2E at night.

```yaml
on:
  pull_request:
    branches: [main]
    types: [opened, reopened, ready_for_review]   # not on every push
    paths-ignore: ['docs/**', '**/*.md']
  schedule:
    - cron: '0 3 * * 1-5'                         # the E2E, on main, on weekday nights
  workflow_dispatch:

concurrency:
  group: ${{ github.workflow }}-${{ github.head_ref || github.ref }}
  cancel-in-progress: true
```

The fast jobs skip a draft (`if: ${{ !github.event.pull_request.draft }}`); the E2E jobs
never run on a pull request (`if: ${{ github.event_name != 'pull_request' }}`). Widen a
trigger only after weighing it against the allowance.

#### `bin/ci-local`: the same jobs, on the machine

`bin/ci-local` replays every job of `ci.yml`, with the same options, on
the current checkout or worktree. One line per step with its status and duration, logs in
`var/ci-local/`, `--fast` without the E2E, `--only php|front|e2e` to rerun one family of
groups. It reruns itself under `machine-lock run` (`dev-standards/symfony-react/machine-lock/`), one
lock for the whole machine: it takes every core, and two runs at once, from two sessions
or two projects, make unrelated tests miss their timeouts. Its core is shared
(`dev-standards/symfony-react/ci-local/`): the project's script keeps only its own steps.

- **Groups run in parallel, each stopping at its first failure**: the PHP analysis, the
  front checks, the E2E preparation (build, schema), then the suites. A common
  preparation step (dependencies, generated types) runs first, since the others read it.
- **Vitest runs alone**, between the analyses and the heavy suites. Next to ParaTest or
  Playwright it misses its timeouts (five seconds a test, one second a `findBy`): fourteen
  red tests in one measured pass, none when it runs alone.
- **PHPUnit runs on ParaTest**, each process on its own SQLite file or, on PostgreSQL, its
  own database (`<base>_test<n>`, created by the test bootstrap from `TEST_TOKEN`, dropped
  at the end of the run); a `postgres` group that shares one database stays sequential.
- **About one process per performance core**, not one per core: `bin/ci-local` reads the
  count from `symfony-react/performance-cores/performance-cores` and keeps a variable to
  override it. ParaTest's default takes every core, and the
  efficiency cores of an Apple chip are slower while Playwright's workers and their
  PHP-FPM run alongside. Measured on 28/10/2026 on an Apple M5 Max (6 performance cores,
  12 efficiency) with PHPUnit on PostgreSQL: 3 min 07 alone on one process, 58 s on four,
  47 s on six, 41 s on eight; a full run took 2 min 10 on six against 4 min 13 to 4 min 52
  on one, and eight saved only 6 s while going past the performance cores.
- **Before switching, check how the test base prepares the schema**: one that drops and
  recreates every table inside
  the per-test transaction (DAMA) takes a lock per table in every process. Measured on a
  second project: 2 131 locks for one recreation, against about 6 400 slots on a local
  PostgreSQL, and `out of shared memory` once ParaTest and the E2E ran together. The
  recreation is rolled back anyway: build the schema once, outside the transaction.
- **Prettier keeps its cache** (`--cache`, in `var/`), and PHPStan its own. oxlint has none
  and needs none (reactony §8). Not Psalm's:
  measured, a warm run after merging main took 674 s instead of about 30.
- **A dev server already running in the folder stops the run before the E2E** with a clear
  message: Symfony accepts one server per folder, and the E2E step failed without saying
  why. Run the gate in a worktree, or stop the dev server.

Measured on one Symfony and React project (3 369 PHPUnit tests, 1 559 Vitest, 51 E2E):
7 min 51 sequential, 2 min 28 with the groups in parallel, Playwright on four workers and
ParaTest.

Jobs (GitHub Actions), all in parallel: the run lasts as long as its longest job, so no
job waits on another and no job carries two slow suites.

```yaml
jobs:
  backend:
    # PHPStan, CS-Fixer, lint:container, doctrine:schema:validate, PHPUnit
  frontend:
    # types target + drift check, tsc, oxlint, Prettier
  vitest:
    # pnpm test, alone: it is the slowest front step
  e2e:
    # Playwright, one job, nightly and on demand only; uploads its own HTML report
```

The E2E job writes and uploads its HTML report itself. A one-shard matrix whose blob a
second job merges reinstalls Composer and pnpm every night to merge one report (40 s of
merging measured, plus the install).

**Measure on the runner, not on your machine.** The standard runner of a private
repository has a fraction of a laptop's cores: a suite that takes seconds locally takes
minutes there, and the cost is usually setup (installing, booting jsdom, compiling), not
the number of tests. Read the step timings before cutting any test.

- **Cache results, not only dependencies**: the PHPStan result cache (its `tmpDir`), the
  PHP-CS-Fixer cache file. Key them on the
  lockfile and the tool's config, with `restore-keys` so a near miss still helps.
- **Every job that runs `pnpm install` installs Composer first** when `package.json`
  points into `vendor/` (`file:vendor/symfony/stimulus-bundle/assets`): without it the
  install fails before any test.
- **Playwright runs one job on the hosted CI.** Sharding it across jobs reinstalled
  everything for each shard, for under a minute of tests each, and billed every shard;
  locally, the parallelism comes from workers (§13, E2E).
- **Vitest shares one jsdom per worker** (`isolate: false`, `pool: 'threads'`), except for
  the files that call `vi.mock`: without isolation the module graph is shared, and a
  module already imported by an earlier file keeps its real dependencies. Two projects:

    ```ts
    // vitest.config.ts
    const MOCKING_FILES = readdirSync('assets', {recursive: true, encoding: 'utf8'})
        .filter((file) => /\.(test|spec)\.tsx?$/.test(file))
        .map((file) => `assets/${file}`)
        .filter((file) => readFileSync(file, 'utf8').includes('vi.mock('));

    projects: [
        {extends: true, test: {name: 'shared', include: [TESTS], exclude: MOCKING_FILES, isolate: false, pool: 'threads'}},
        {extends: true, test: {name: 'isolated', include: MOCKING_FILES}},
    ],
    ```

    The price: a test that leaves state behind (DOM appended by hand, a global, an
    animation frame still running) hands it to the next file. Prove the suite green in
    random order (`--sequence.shuffle`) before switching, and mock in the setup file any
    library that keeps drawing after its test (a canvas animation, a confetti).

### The recipe, as a checklist

What every Symfony + React project of the stack runs, one line per fact that can be read
in the repository, with its reason and, where there is one, its measure. The subsections
above give the details. `/gap-code` checks this list.

#### `bin/ci-local`

- [ ] **Built on the shared library** (`ci-local/ci-local-lib.sh`): the project's script
  sources it, declares its groups, each in a family (`php`, `front`, `e2e`), and keeps
  only its own steps. The library carries the mechanisms, described in
  `ci-local/README.md`: `--fast`, `--only <family>` and `--spec <file>` with the refusal of
  the combinations that contradict each other, the rerun under `machine-lock`, the groups
  and their meeting points through marker files, the timeline, the processor sampled while
  Vitest runs, the throwaway databases dropped by a `trap … EXIT`, the warnings at start
  and the summary. Three copies of 866 to 981 lines had drifted apart: a fix landed in one
  and not the others.
- [ ] **Four groups in parallel after a common preparation** (dependencies, environments,
  databases): PHP, Front, Vitest, E2E, each stopping at its first failure, PHP and Front at
  `nice 10`. The Vite build waits for `pnpm types`, PHPUnit for the build.
- [ ] **Vitest alone**, after the analyses and the build, before PHPUnit, oxlint and the
  E2E server, through `vitest_step`. Next to them it missed its timeouts (see « Vitest runs
  alone » above).
- [ ] **A fixed E2E port refused when taken, or a free port derived from the worktree's
  path**, so two worktrees never meet on one; `ci_e2e_preflight` refuses a Symfony server
  already serving the folder.

#### PHPUnit

- [ ] **ParaTest on the performance cores** (`performance-cores`), with a variable that
  overrides the count, and the count printed on the PHPUnit line, the missing script
  included (`performance-cores/README.md`).
- [ ] **One database per process**: `dbname_suffix: '…_test%env(default::TEST_TOKEN)%'`
  on PostgreSQL, one SQLite file per `TEST_TOKEN` otherwise. The bootstrap
  creates its database when missing, so a `vendor/bin/paratest` run by hand works: where
  `bin/ci-local` creates them instead, a hand run meets missing databases and Foundry logs
  a CRITICAL. The ParaTest parent, which only lists the tests, touches no database.
- [ ] **`TEST_TOKEN` read before Dotenv** in `tests/bootstrap.php`: the ParaTest parent goes
  through the bootstrap too, and its `SYMFONY_DOTENV_VARS`, inherited by every process,
  makes Dotenv put the empty `TEST_TOKEN=` of `.env` back over the token ParaTest gave.
- [ ] **`cache.app` and every pool on disk, one folder per process**:
  `framework.cache.directory: '%kernel.share_dir%/pools/app%env(default::TEST_TOKEN)%'`
  under `when@test`, the disk pools cleared before each test since DAMA's rollback does not
  reach them, and a test that keeps their list complete. Shared, a test clears the rate
  limiter another process is testing: the login throttling, counted in `cache.app` on
  disk, gave 429s on close runs.
- [ ] **Disk storages one folder per process and per E2E worker**: a local Flysystem
  adapter suffixes its folder with `TEST_TOKEN`, or `E2E_WORKER` on the E2E server. Shared,
  a test that compares a folder before and after a request reads
  what the E2E seed and the other processes write there meanwhile. A storage on a mocked
  S3 client has nothing to share.
- [ ] **The bootstrap refuses a remote database and a name without « test »**, on every
  connection (« Mandatory safeguard » below).
- [ ] **One test database per role**: the hook and the local CI each take theirs. Foundry's
  reset cuts every other connection to the database (`pg_terminate_backend`), so a commit
  made during a local CI cut its PHPUnit, « terminating connection due to administrator
  command ». A hook whose tests need no database avoids the question.
- [ ] **One test database per worktree**: `bin/phpunit` or `vendor/bin/paratest` run in a
  linked worktree appends that worktree's suffix (`worktree-database/`) to the name, on
  every connection the tests write to, and the main checkout keeps its name. The
  bootstrap drops and recreates the schema: two runs from two worktrees on the one
  database of `.env.test` broke each other. The local CI and the hook keep the names of
  their role, and the leftovers of removed worktrees are listed by `worktree-database
  orphans`. A SQLite file in the worktree's `var/` is already its own.
- [ ] **The schema built once per process by the bootstrap**, outside DAMA's transaction
  (« Before switching » above).
- [ ] **Random order, seed printed**: `executionOrder="random"` in `phpunit.xml.dist`;
  PHPUnit prints `Random Seed:`, replayed with
  `--order-by=random --random-seed=<seed>` (PHPUnit 13.5; `--random-order-seed` before it,
  deprecated since and removed in 14). Under ParaTest, which process takes which
  file depends on timing, so an order dependency between files can take several seeds to
  come back. One already broke a test through a cache that survived its rollback.

#### Playwright

- [ ] **Four workers, one database each**, behind one server, the worker index bounded by
  the middleware, and every `bin/console` a spec runs
  carrying its worker (`E2E_WORKER`, through a `workerEnv()` helper).
- [ ] **Seed and `storageState` per worker**: `setup` seeds every database in parallel and
  logs in on each, its timeout multiplied by the number of workers.
- [ ] **`failOnFlakyTests` in CI, `retries: 0` on the specs that change a state**, and
  `forbidOnly: true` everywhere (« E2E with Playwright » above).
- [ ] **One strict axe helper** on every page a spec reaches: no tag filter, `target-size`
  on, the `colorParse` incomplete results failing, animations settled (above).
- [ ] **One clean-render helper** (`assertRendersCleanly`, above).
- [ ] **Passwords hashed at the test cost** on the E2E server (above).
- [ ] **Guards that keep the specs in step with the app**: every EasyAdmin CRUD has its
  line in the admin smoke spec (`AdminSmokeCoverageTest`), and every URL written in
  `e2e/` still matches a route (`BrowserSpecRoutesTest`), both PHPUnit tests.
- [ ] **A separate kernel cache for the E2E server** (`APP_CACHE_DIR=var/cache/e2e`),
  emptied before and after, since the PHP group warms `var/cache/test` at the same time;
  the server's log printed when a spec fails.

#### Vitest

- [ ] **Projects by environment, then by isolation**: a `node` project for the `.ts` tests
  that need no DOM, with a strict list of the exceptions that fails on a stale entry; in jsdom, a shared project (`isolate: false`,
  `pool: 'threads'`) and an isolated one for the files that call `vi.mock` or change the
  time zone. One jsdom per worker instead of one per file: 81 s to 17 s on one project.
- [ ] **State undone after each test**: `restoreMocks`, `unstubGlobals`, real timers back
  in the setup file, the query client cleared (`queryClient.clear()`), and
  `document.body.innerHTML = ''` right after `cleanup()`, in the same hook. `cleanup()`
  unmounts only what `render()` mounted: a test writing `document.body.innerHTML` left
  its `<details>` to the next file of its worker in the shared project, whose first Tab
  landed on that `<summary>`, red or green with the split of files between workers.
  `localStorage.clear()` and `sessionStorage.clear()` in the same hook: a filter a
  component saved there hid, to the shuffled next test, the row it meant to click.
- [ ] **MSW fails on any request no handler serves**: `server.listen({onUnhandledFrame:
  'error'})` in MSW 3 (`onUnhandledRequest` in MSW 2). A request that falls through
  otherwise reaches the network or waits for its timeout, and the test passes on the
  caller's fallback.
- [ ] **Vitest ≥ 5.1.0, and a reporter that fails a run where a test missed its setup
  files**: 5.0.x did not re-evaluate the setup files of a non-isolated worker after a
  `vitest related`, and its module cache carried that to the following runs
  (vitest-dev/vitest#11586): no MSW, the DOM of the previous file, 23 to 42 of 345 tests
  red on one project. Each setup file counts itself in `task.meta.setupFilesRan` from its
  `beforeEach`, and the reporter (`assets/test-setup-guard.ts`) names the files short of
  the count.
- [ ] **One pass, under the CI's Node**: the latest of the major the workflow installs
  (`npx -y node@26 …`), since a test once broke only under 22.23. Not two full
  passes, one under each Node: Vitest is on the critical path, run alone. `npx -y`
  resolves the version from the registry on every run.
- [ ] **`--maxWorkers="$(nproc)"` on the hosted CI**: Vitest's default is one worker fewer
  than the cores, so one on a two-core runner, the other core idle: 5 min 45 there against
  32 s locally on one project.
- [ ] **Random order, seed printed**: `sequence: {shuffle: true}`, replayed with
  `pnpm vitest run --sequence.seed=<seed>`. A form test whose request left before an email
  check answered only failed in another order.
- [ ] **Lint guards on the test files**: an assignment, a `delete` or an
  `Object.defineProperty`/`Reflect.defineProperty` on a global, an inline
  `vi.useFakeTimers`, and a real wait (`setTimeout` in a `new Promise`, MSW's `delay`
  except `'infinite'`) are refused at commit. The doctrine of
  `react/react-guidelines.md` §5 becomes a check.

#### Caches

- [ ] **Prettier** with `--cache --cache-strategy content`, its file in `var/`.
- [ ] **PHPStan's `tmpDir` in `var/cache/phpstan`**, which the local CI does not empty, and
  the PHP-CS-Fixer cache, both kept between hosted runs.
- [ ] **No lint cache**: oxlint has none, and its version is pinned exactly (reactony §8).
- [ ] **No Psalm cache.**

#### Pre-commit hook

- [ ] **What it runs**, in the order of the example in §14 (« Project-wide checks in the
  pre-commit hook »): lint-staged on the staged files, `bin/check-mechanical`,
  `pnpm type-check`, PHPStan, `lint:container`, `doctrine:schema:validate`, the drift of `pnpm types`, the
  OpenAPI diff, and the architecture tests (without a database, or on a database of the
  hook's own).
- [ ] **The debug container repaired** before `lint:container`: when
  `var/cache/dev/*DevDebugContainer.ser` is missing or empty (`-s`, not `-f`), the dev
  cache is rebuilt with 1 GB (« 128M is not enough », §14).
- [ ] **Its duration measured and written down**, like the local CI's. On a new worktree
  on 28/10/2026 it took 78 s, 53 of them in the architecture tests on a cold test
  cache.

#### Hosted CI

- [ ] **`timeout-minutes` on every job**, held by a test that reads the workflows: without it a hung job runs 360 minutes, GitHub's
  default, billed.
- [ ] **The fast jobs at night too, with the E2E**: `composer audit` and `pnpm audit` turn
  main red the morning a CVE is published, with no PR open (`symfony/mime`,
  CVE-2026-45070, on 29/10/2026). So the audits run
  every night, whether main moved or not; only the long E2E may skip a night when main has
  not moved in 24 h, since it tests nothing new. GitHub
  sends the failure of a scheduled run only to whoever last changed its `cron`: the others
  read it on the Actions page. `pnpm audit` without `--prod`: the Vite and Vitest floors
  sit in devDependencies, which run on every machine and in the CI, and nothing else
  watches npm. Its settings live in the `audit` section of `pnpm-workspace.yaml` (pnpm
  ≥ 11.16): `level: high`, and an advisory with no fix yet under `ignore`, by its GHSA,
  its reason in a comment beside it.
- [ ] **Everything pinned**: actions by commit SHA, the tag in a trailing comment, and every binary downloaded by its version and checked against its SHA-256
  (`sha256sum -c`).
- [ ] **`permissions: contents: read`** at the top of the workflow, since no job pushes,
  comments or publishes.
- [ ] **Dependabot on `github-actions` only**, grouped, weekly: it moves each SHA and its
  tag comment together. Not on `composer` nor `npm`: a PHPStan bump finds new errors,
  which no automatic PR fixes (six opened on one project in ten days, all red, none
  merged), and the night audits already catch a published vulnerability. Version bumps
  are done by hand, their new errors with them.

#### Entry points

- [ ] **The commands of the table in §14 (« Commands »), under those names**: `bin/ci-local`,
  `bin/worktree-setup`, `bin/check-mechanical`, `bin/phpunit` (the recipe's file), and the
  `package.json` scripts `dev`, `build`, `types`, `test`, `test:watch`, `test:e2e`,
  `test:e2e:ui`, `type-check`, `lint`, `lint:fix`, `format` (writes), `format:check`.
- [ ] **No Makefile**, or one under a month old that only aliases the commands above and
  prints them.
- [ ] **The same pnpm in `packageManager`** as the other projects of the stack, `.nvmrc` on
  the Node major of CleverCloud and read by every workflow, `CC_NODE_VERSION` on every
  CleverCloud app, the CI's PostgreSQL image on
  the production add-on's major.
- [ ] **`docs/tests-et-ci.md`** for the hook, the local CI and the tests, and a
  « Commands » section in `AGENTS.md` that names them.

#### A new worktree

- [ ] **`bin/worktree-setup`** before the first commit: the shared script
  (`worktree-setup/README.md`), dependencies, the dev cache with its `.ser`, the hook, the
  links of `docs/`.
- [ ] **`dev-standards` found through `git rev-parse --git-common-dir`** by every script
  that calls into it, so they work from `.claude/worktrees/` too
  (`machine-lock/README.md`, « Finding dev-standards from a worktree »).

---

## 14. Quality Assurance: static analysis and formatting

Static analysis replaces the IDE inspections (PHPStorm, the Symfony plugin). These tools are bundled in the **`/quality` skill** (Claude Code), to run before committing or to check quality mid-development.

### Commands: the same entry points in every project

An agent arriving in any project of the stack types the same commands, and they do the
same thing. Three projects had drifted apart: `make types` in two and `pnpm types` in the
third, `make ci-local` against `pnpm ci:local`, a `make test` that existed in one only,
a `bin/phpunit` missing from one, a `pnpm format` that wrote in two and only checked in
the third. Each name was right where it was born; together they made every instruction
a guess.

Three layers, each with one job:

- **`bin/` orchestrates**: what chains several tools, takes the machine lock or calls
  into `dev-standards`. Bash or PHP, runnable as is, no task runner to install.
- **`package.json` scripts** name the front tasks and the types pipeline, which ends in
  a Node tool (`pnpm run` lists them).
- **The PHP tools are called directly**: `vendor/bin/phpstan analyse`,
  `vendor/bin/php-cs-fixer fix`, `bin/console`, `bin/phpunit`. Each finds its own
  configuration (`phpstan.neon`, `phpstan.dist.neon`, `.php-cs-fixer.dist.php`), so a
  Composer script would only add a layer, and its 300-second process timeout.

**No Makefile, and no Castor.** Symfony's documentation prescribes no task runner (it
documents the Symfony CLI, `bin/console` and Flex recipes), and the scripts above already
cover every task: a Makefile only renamed them, with targets that drifted from one project
to the next. Castor is one more tool to install on every machine and in CI for the same
renaming. A project that still has a Makefile keeps it as a deprecated alias layer for one
month after the switch, each target printing the canonical command before running it, then
deletes it.

| Task | Command | Notes |
|---|---|---|
| Set up a new worktree | `bin/worktree-setup` | `--build` adds `pnpm build` (`worktree-setup/README.md`) |
| The gate before a merge | `bin/ci-local` | `--fast`, `--only php\|front\|e2e`, `--spec e2e/x.spec.ts`; takes `machine-lock` |
| The whole PHP suite | `bin/ci-local --only php` | ParaTest on the performance cores, under the lock |
| One PHPUnit file or filter | `bin/phpunit <path>` / `--filter` | the file of the `phpunit/phpunit` recipe, nothing added |
| One Playwright spec | `bin/ci-local --spec e2e/x.spec.ts` | `pnpm test:e2e <spec>` against a server already running |
| Mechanical rules | `bin/check-mechanical` | `--all`, `--rules` |
| Generated types and SDK | `pnpm types` | the dump written beside then renamed, then `openapi-ts` |
| Vitest | `pnpm test` | `pnpm test:watch` |
| Playwright, interactive | `pnpm test:e2e:ui` | |
| TypeScript | `pnpm type-check` | every `tsconfig` the project has, `tsc --noEmit` each |
| oxlint | `pnpm lint` | `pnpm lint:fix` writes |
| Knip | `pnpm knip` | unused files, exports and dependencies |
| Prettier | `pnpm format:check` | `pnpm format` writes |
| Every check at once | `/quality` | the skill, which reads this table |
| Dev server | `symfony server:start`, `pnpm dev` | `pnpm build` for production |
| Schema | `bin/console doctrine:schema:update --force` | no migrations, §19 |

A command a project adds for itself (a data import, a guard of its own) gets a name no
other project uses for something else, and its `AGENTS.md` lists it. The `types` script
dumps OpenAPI to `openapi.yaml.tmp` and renames it once the dump succeeds: a redirection
straight into `openapi.yaml` truncates the file before the kernel boots, and a kernel that
fails to boot left an empty contract in the tree. Formatting the generated code, when a
project formats it, belongs to `openapi-ts.config.ts` (`output.postProcess`), not to the
script.

**Versions read from one place each**, the same in every project:

- **pnpm**: the `packageManager` field, one version for the stack (corepack reads it on
  CleverCloud, pnpm itself on the machine, `pnpm/action-setup` in CI), its settings in
  `pnpm-workspace.yaml`, which pnpm reads since 11 instead of `package.json` and `.npmrc`.
  Its floors are in `react/react-guidelines.md` §4. This stack stays on the 11 line,
  **≥ 11.28.5**, until a preprod build on CleverCloud proves pnpm 12 (`watch.md`).
  Since 11.1.3 a frozen install checks the lockfile against `minimumReleaseAge`, 24 h by
  default: a bump resolved by that pnpm writes its too-young versions into
  `minimumReleaseAgeExclude`, committed with the lockfile, or CleverCloud's install fails
  with `ERR_PNPM_MINIMUM_RELEASE_AGE_VIOLATION` until the versions are a day old.
- **Node**: the active LTS, 26. `.nvmrc` holds the major CleverCloud runs
  (`CC_NODE_VERSION`), every workflow reads it (`node-version-file: .nvmrc`), and
  `engines.node` gives the floor. `CC_NODE_VERSION` is set on every CleverCloud app,
  production and preprod: CleverCloud deletes `.nvmrc` at deploy, and the variable takes
  precedence over `engines.node`. Node no longer ships corepack since 25, so the hook runs
  `npm install --global --prefix "$HOME/.local" corepack`, then `corepack enable
  --install-directory "$HOME/.local/bin"`, with that directory exported on the build's
  `PATH`: Clever's Node folder holds only node, npm and npx, and a plain `npm install -g`
  fails there with `EACCES`. A Node change is proven with `clever restart
  --without-cache`: a plain restart reuses the build cache and builds nothing.
- **PHP**: the `CC_PHP_VERSION` of the production app (« PHP 8.5 » above). A project whose
  production still runs an older minor keeps a CI job that holds the code to it, until
  production moves.
- **PostgreSQL**: the major of the production add-on (`POSTGRESQL_ADDON_VERSION` in
  `clever env`), in `server_version`, every `serverVersion=` of the `.env` files, the CI
  service image and the compose file. A CI on 15 against a production on 18 tests another
  server: PostgreSQL 18 changed the SQLSTATE of a refused `ON DELETE RESTRICT` (23001),
  which DBAL maps to `ForeignKeyConstraintViolationException` only from 4.5.1 (§8). The
  preprod add-on is on a dedicated plan (XXS Tiny Space), never Clever's free `dev` plan:
  that is a shared cluster whose version Clever alone moves, so it lags the security
  floor and cannot follow production to its next major (`watch.md`).

**The same documents in the same places**: `AGENTS.md` names these commands in a
« Commands » section and lists only what the project adds; `docs/tests-et-ci.md` describes
the hook, `bin/ci-local`, the test helpers and the measurements, whatever the project.

**`.editorconfig` follows Prettier, not the other way round.** Prettier takes `indent_size`
from `.editorconfig` for every option `.prettierrc` leaves out: in a project whose
`.prettierrc` sets no `tabWidth`, moving CSS and JSON to 2 in `.editorconfig` turned eight
files red in `pnpm format:check` without a byte of them changing. The two files align
together, with `tabWidth` written in `.prettierrc`, in a commit of its own that reformats
the files it moves.

### PHPStan: static analysis
PHPStan (v2.x) with the `phpstan-symfony`, `phpstan-doctrine` and `phpstan-deprecation-rules` extensions. Target: **level 9 minimum, level 10 (`max`) recommended**, climbing with a baseline rather than staying stuck on the excuse of legacy code. The baseline is a step, not a resting place: emptied, it is deleted, and a test refuses its return (measured on one project: 808 errors fixed, nine of them real defects). `phpstan-strict-rules` + `bleedingEdge.neon` as the state-of-the-art option.

```bash
composer require --dev phpstan/phpstan phpstan/phpstan-symfony phpstan/phpstan-doctrine phpstan/phpstan-deprecation-rules
```

```neon
# phpstan.neon
includes:
    - vendor/phpstan/phpstan-symfony/extension.neon
    - vendor/phpstan/phpstan-doctrine/extension.neon
    - vendor/phpstan/phpstan-deprecation-rules/rules.neon

parameters:
    level: max
    paths:
        - src
    symfony:
        containerXmlPath: var/cache/dev/App_KernelDevDebugContainer.xml
    # #[\Override] on every method that redefines a parent's or an interface's: a renamed
    # parent method then fails at load time. `phpstan analyse --fix` adds the missing ones.
    checkMissingOverrideMethodAttribute: true
```

```bash
vendor/bin/phpstan analyse
```

#### `class.nameCase` never goes in the baseline

macOS is case-insensitive, Linux is not. A `use` written `Google\Service\GroupsSettings`
when the real class is `Groupssettings` autoloads fine locally and hard-crashes in CI and
in production with "Class not found". PHPStan reports it as
`Class X referenced with incorrect case` under the `class.nameCase` identifier, so
baselining that identifier hides a live bug behind a green local build. Fix these, never
tolerate them. Same reflex for a file renamed with only a case change: git on macOS may
not record it.

#### AbstractAppController: typing `getUser()`

`AbstractController::getUser()` returns `UserInterface|null`, so PHPStan doesn't know it is your `User` entity. Write a base controller that types the return:

```php
abstract class AbstractAppController extends AbstractController
{
    protected function getUser(): User
    {
        $user = parent::getUser();
        if (!$user instanceof User) {
            throw new AccessDeniedException();
        }
        return $user;
    }
}
```

Every controller extends `AbstractAppController` instead of `AbstractController`.

#### Native PHP types rather than PHPDoc

When PHP can express the type natively, use the PHP type, not a `@param`/`@return` PHPDoc. PHPDoc is reserved for types PHP doesn't support (`array<string, mixed>`, `Collection<int, User>`, `list<string>`).

PHP-CS-Fixer converts them automatically with the `phpdoc_to_param_type`, `phpdoc_to_return_type` and `phpdoc_to_property_type` rules.

#### Doctrine collections: generics

Annotate `Collection` properties with the generic type so PHPStan understands the loops:

```php
/** @var Collection<int, UserAction> */
#[ORM\OneToMany(targetEntity: UserAction::class, mappedBy: 'user')]
private Collection $userActions;
```

### PHP-CS-Fixer: formatting

On a **Symfony** project, use the **`@Symfony`** ruleset, then the migration set for the target PHP version, **`@PHP8x5Migration`** (the runtime is on 8.5; `@PHP85Migration` is its deprecated alias since 3.95), placed **after** `@Symfony`. It doesn't touch `concat_space`, but if you stack another set on top, re-assert `concat_space: { spacing: 'none' }` explicitly to keep the Symfony style.

⚠️ **Do not stack `@PER-CS3x0` on top of `@Symfony`**: the two contradict each other on `concat_space` (`@Symfony` uses `'none'` → `'a'.'b'`; `@PER-CS3x0` uses `'one'` → `'a' . 'b'`). Stacked after `@Symfony`, `@PER-CS3x0` wins and reformats the whole repo into a non-Symfony style. `@PER-CS3x0` is the right choice for **framework-agnostic libraries**, not for a Symfony project.

```bash
composer require --dev friendsofphp/php-cs-fixer
```

```bash
# Check (/quality):
vendor/bin/php-cs-fixer fix --dry-run --diff

# Apply:
vendor/bin/php-cs-fixer fix
```

### Symfony validations

```bash
# Doctrine mappings (replaces PHPStorm's real-time validation)
php bin/console doctrine:schema:validate --skip-sync

# DI container compilation
php -d memory_limit=256M bin/console lint:container
```

### Psalm: taint analysis (optional, in CI)

Psalm detects security vulnerabilities (SQL injection, XSS, command injection) by statically analysing data flow, a capability PHPStan doesn't have. Recommended in CI for projects handling user input.

```bash
composer require --dev vimeo/psalm psalm/plugin-symfony
vendor/bin/psalm --taint-analysis
```

**`psalm/plugin-symfony` ≥ 5.20.** Below it, Psalm crashes on the debug container of Symfony 8.2 (`lazy_proxy` and `env_closure` arguments), and a script that rewrites those types in a copy of the container goes away with the bump. Since 5.20, controller arguments (`#[Route]` path parameters, `#[MapQueryParameter]`, `#[MapQueryString]`, `#[MapRequestPayload]`, `#[MapRequestHeader]`) are taint sources with no stub: the bump reports new `Tainted*` issues, each one to read, not to add to a baseline in bulk. A `tagged_class_map` argument still crashes 5.20.0.

**A silent taint run proves nothing until a witness speaks.** Measured on Psalm 7.29 with `psalm/plugin-symfony` 5.16 and Symfony 8.2: `Request::toArray()` is no source (`get()`, `getString()` and `getContent()` are), and DBAL (`executeQuery`, `fetchAssociative`…), the ORM `QueryBuilder` (`andWhere`, `set`, `orderBy` and its direction…), the `Expr` methods (`eq`, `like`, `lower`…, all but `literal`), `EntityManager::createQuery` and `createNativeQuery` are no SQL sink, so a request value concatenated into a query passes without a word. A project stub marks them (`@psalm-taint-source input`, `@psalm-taint-sink sql`), and a witness class, one sink per source and per sink family (`get`, `getString`, `toArray` and `getContent` to HTML, DBAL, the `QueryBuilder`, `Expr` and `createQuery` to SQL), must be reported at each of its sinks: the script that runs Psalm fails when the witness goes quiet. `loadLibraryPlugins="false"` in `psalm.xml`: since 7.29 Psalm loads the plugins its libraries ship, and the Doctrine one's stubs override the project stub's SQL sinks. Psalm 7 also checks types in the same run: `errorLevel="8"` and scoped `issueHandlers` keep it on taint, PHPStan owning the types.

### Composer audit: vulnerabilities

```bash
composer audit
```

**Composer ≥ 2.10 on the machine that runs `composer update`.** 2.9 refuses a version
with a published advisory at `update` and `require` (`audit.block-insecure`, on by
default), and 2.10 removes the versions Packagist flags as malware from resolution. Both
act when the lock is resolved, not at `composer install` from it, so the version that
counts is the one on the machine that moves the lock. `composer --version`, then
`composer self-update`.

### Removing a bundle: Flex deletes the files its recipe owned

`composer remove` on a package that has a Flex recipe triggers that recipe's
`unconfigure`, and `CopyFromRecipeConfigurator::unconfigure()` deletes every file the
recipe is recorded as owning, modified by hand or not. Removing
`symfony/webpack-encore-bundle` this way takes `package.json`, `assets/app.js`,
`assets/styles/app.css` and `webpack.config.js` with it, and strips the
`###> symfony/webpack-encore-bundle ###` block from `.gitignore`, which is where
`/node_modules/` and `/public/build/` were declared. The next commit then carries
`node_modules/`.

So: commit a clean state first, so `git checkout <file>` can bring anything back, and
read `git status` afterwards looking for unexpected `D` lines and a shrunken
`.gitignore`. `symfony.lock` lists what each recipe owns.

### After a Symfony version bump

Two failures that neither the pre-commit hook nor PHPStan will show you.

**Purge every environment's cache, not just dev.** Composer's post-install `cache:clear`
covers dev; `var/cache/test` stays compiled against the old version. A minor bump can
remove an internal class, and the PHP files written by `symfony/cache` still reference
it, so every Twig page 500s and the test suite drowns in false failures. `rm -rf
var/cache/dev var/cache/test`, then `cache:clear` (raise `memory_limit`, the default
128M is not enough).

**Run the whole PHPUnit suite.** PHPStan analyses `src/` only, so an incompatibility in
`tests/` sails through the hook. A new method on `KernelTestCase` colliding with a test
helper of the same name is a fatal error at suite load, not a failing assertion.

**Moving to 8.2** changes what the project writes or configures:

- `phpunit.xml.dist` declares `KERNEL_CLASS`, `APP_ENV` and `APP_DEBUG` with `<server>`,
  not `<env>`: `KernelTestCase` reads `$_SERVER` first.
- A project that configures a secrets vault defines the variable behind
  `framework.secret` itself: it is no longer derived from `SYMFONY_DECRYPTION_SECRET`,
  and a vault directory missing at build time no longer loads env vars.
- `framework.scheduler.use_messenger_routing: true`, explicitly: leaving it unset is
  deprecated. `Schedule::with()` is deprecated and returns an empty schedule: build with
  `add()`.
- Type `Symfony\Contracts\EventDispatcher\EventDispatcherInterface`, whose component
  counterpart loses its autowiring alias. A test registers a listener service instead of
  calling `addListener()` on the container's dispatcher.
- `framework.ide` becomes the `SYMFONY_IDE` variable.
- FrameworkBundle is split into one bundle per component: the `framework.*` keys keep
  working as aliases, `asset`, `translation` and `workflow` become root keys, and
  `debug:config framework <key>` no longer resolves the moved sections.
- A bundle option that selects services (`security.firewalls.*.stateless`,
  `router.utf8`…) resolves its env var at compile time: changing that variable means
  rebuilding the container, not restarting PHP.
- An `access_control` rule takes one attribute: `roles: [ROLE_ADMIN, ROLE_SUPPORT]`, or
  `roles` next to `allow_if`, is deprecated. Write a single `allow_if`
  (`is_granted("ROLE_ADMIN") or is_granted("ROLE_SUPPORT")`) or a role both inherit;
  splitting it into two rules does not work, since only the first matching rule applies.
- `cache.rate_limiter` and `cache.scheduler` move back to `cache.app` without a word: the
  RateLimiterBundle and the SchedulerBundle define them with `parent: cache.app` after
  `framework.cache.pools` is read, so a pool declared there is overridden. Login
  throttling then counts on each instance's disk again, and the schedule's state is lost,
  both reset by every deploy. Declare them under `services:` in `cache.yaml` (`parent:
  cache.adapter.doctrine_dbal`, `tags: [cache.pool]`), which loads after the bundles, and
  check them with `debug:container`.
- `#[IsCsrfTokenValid]` throws `Security\Http\Exception\InvalidCsrfTokenException`, a 403
  `HttpException`, instead of the authentication exception that sent the user to the login
  page, and every expired form becomes a Sentry error. A `kernel.exception` listener sends
  the user back to the page they came from (a same-origin `Referer`, a safe internal page
  otherwise) with a flash saying the session expired and to try again.
- `loginUser()` reads the clock: a test replaces `clock` before calling it, or moves it
  with `get('clock')->modify()`.
- HttpClient no longer follows an `https://` to `http://` redirect: it returns the 3xx with
  its target in `getInfo('redirect_url')`, and a client reading third-party sites treats it
  as an unreadable page, not as an upstream failure.
- `config/routes/security.yaml` imports `security.route_loader`;
  `security.route_loader.logout` is deprecated.

**And deletes what 8.2 does itself**, each removal in the same commit as the bump:

- The `when@test` block that lowers the password hashers' cost, and
  `validation.not_compromised_password: false`: under `framework.test`, Symfony takes the
  lowest bcrypt and argon2 costs and accepts every password, unless the project sets them.
- `auto_mapping` and the `mappings:` of `doctrine.yaml`, with the
  `exclude: '../src/Entity/'` of `services.yaml`: the container tags the `#[ORM\Entity]`
  classes it scans and DoctrineBundle 3.4 registers them. An entity directory still
  excluded is no longer mapped.
- The `cache.rate_limiter` cleared in a test's `setUp()`: the limiters are reset at the end
  of each test. A limiter with its own `cache_pool` is not: it takes the
  `kernel.test_state` tag on a service that clears it.
- The email assertions placed before `followRedirect()`: `assertEmailCount()` and its
  siblings now see every email of the test, whichever request sent it. A test expecting no
  email after a second request counts the first one's too, and is rewritten.
- A service set again in the container before each request of a test: the
  `configure_container` closure of `createClient()` sets it after every kernel boot.
- A `RedirectController` route with `defaults.route` or `defaults.path`, and a controller
  that only renders a template: `redirect_to_route:`, `redirect_to:` and `template:`
  routes (§3 « URL naming convention »).
- An `isEqualTo()` written only to log out an account deactivated mid-session:
  `user_checker_on_refresh: true` on the firewall runs its user checker at every refresh.
- A `#[CurrentUser]` argument, or a public controller method, that exists only for a
  `#[RateLimit]` or `#[Lock]` key: the key calls `current_user()`.
- A lock acquired and released by hand in a controller: `#[Lock]` (§3).
- A `ScheduleProviderInterface` written only to call `stateful()`, `lock()` and
  `processOnlyLastMissedRun()`: `scheduler.schedules.<name>` sets them (`stateful: true`,
  `process_only_last_missed_run: true`). Its lock keeps the factory's 300 s TTL, so a
  longer task needs a keepalive, and it replaces the lock of a provider of the same name:
  a schedule whose lock a listener refreshes stays out of the config.
- A listener `priority` explained by a comment naming its neighbour: `before:` and
  `after:` (§3 « Listener order »), the firewall included.

### Two local failures that are never the code

Both cost an hour every time they recur, and neither leaves a useful error message.

- **The test database still carries another branch's schema.** After switching branches,
  the leftover tables and their foreign keys make the bootstrap's drop fail quietly and
  the create fail loudly. `APP_ENV=test bin/console doctrine:database:drop --force` then
  `:create`, and let the bootstrap rebuild.
- **128M is not enough.** `cache:clear`, `lint:container`, PHPStan and PHPUnit all die on
  it, and the husky hook fails on the symptom rather than the cause. `--memory-limit=1G`
  for PHPStan, `php -d memory_limit=512M` for the console and the test runner. The
  `cache:clear` of Composer's auto-scripts dies there after writing the debug container's
  `.xml` and before its `.ser`; the `.xml` staying fresh, nothing rewrites the `.ser`, and
  `lint:container` fails reading it until `var/cache/dev` is rebuilt with 1 GB
  (`worktree-setup/README.md`).

> Frontend quality tools (oxlint, Prettier, `tsc`): `docs/reactony.md` §8.

### Pre-commit: husky + lint-staged

```bash
pnpm add -D husky lint-staged
pnpm husky init
```
`.husky/pre-commit`:

```sh
pnpm lint-staged
```

`package.json`:

```json
"lint-staged": {
    "*.php": [
        "vendor/bin/php-cs-fixer fix --config=.php-cs-fixer.dist.php --path-mode=intersection --"
    ],
    "*.{ts,tsx}": [
        "oxlint --fix --no-error-on-unmatched-pattern",
        "prettier --write"
    ]
}
```

The `fix` / `--write` steps re-stage the auto-corrected files.

> **PHP-CS-Fixer gotcha**: with several paths as arguments (the lint-staged case), you need an explicit `--config=<path>` and `--path-mode=intersection` so the config's finder correctly narrows to the files passed. The `--` separates options from paths.

That intersection is also a blind spot: the hook only sees staged files, while CI runs
`--dry-run` on the whole repository. A violation sitting in a file nobody touched passes
the commit and turns CI red. When CI fails on CS-Fixer after a clean commit, read the CI
diff to find the guilty file instead of searching the commit's own changes.

### Project-wide checks in the pre-commit hook

lint-staged works at file level. But the checks that need the whole project (static analysis, DI validation, generated-type drift) are **fast enough for a pre-commit hook** on an average Symfony project: no excuse for relegating them to CI only. Measure the real cost before deciding.

The `.husky/pre-commit` every project of the stack runs, in this order; a project inserts
its own checks where they belong and says why in a comment:

```sh
#!/usr/bin/env sh
set -e

# The debug container: PHPStan reads its .xml, lint:container its .ser (« 128M is not enough »).
container_ser=$(ls var/cache/dev/*DevDebugContainer.ser 2> /dev/null | head -n 1)
if [ -z "$container_ser" ] || [ ! -s "$container_ser" ]; then
    rm -rf var/cache/dev
    php -d memory_limit=1G bin/console cache:warmup --env=dev -q
fi

bin/check-mechanical
pnpm exec lint-staged

pnpm type-check
vendor/bin/phpstan analyse --memory-limit=1G --no-progress
php -d memory_limit=256M bin/console lint:container -q
php -d memory_limit=512M bin/console doctrine:schema:validate --skip-sync -q

# The architecture tests, without a database or on one of the hook's own
bin/phpunit --no-progress tests/Architecture

# Detect drift between generated types and current entities/DTOs
pnpm types > /dev/null
if ! git diff --quiet -- openapi.yaml assets/lib/api/; then
    echo "✖ Generated types drifted. Re-stage with: git add openapi.yaml assets/lib/api/"
    exit 1
fi

# Then the API contract against main (oasdiff), as the project runs it
```

Orders of magnitude observed on a mid-sized Symfony + React project:

| Check | Typical time |
|---|---|
| `lint:container` | ~0.5s |
| `schema:validate --skip-sync` | ~0.3s |
| types target + drift | ~2s |
| `tsc --noEmit` | ~8s |
| PHPStan level 9/10 (full) | ~8s |
| **Pre-commit total** | **~15-20s** |

Not tolerable on a project where you commit ten times an hour, but at a normal feature rhythm (2 to 5 commits per feature) it is the price of a "no silent regression at commit time" guarantee. If the project grows and this passes ~30s, degrade to "PHPStan + tsc in CI only, the rest in the pre-commit hook".

> With TypeScript 7 (native, GA; migration in reactony §8), `tsc --noEmit` drops from ~8s to ~1s.

**Only the tests (unit + functional) stay OUT of the pre-commit hook**: they can climb to several minutes. Those belong in CI.

### Mechanical rules: refused at commit, not found at audit

Every forbidden anti-pattern that reduces to a pattern in the text is refused by the gate, not left for `/gap-code` to find pass after pass: a raw palette colour, `target="_blank"` without `rel`, island props read by hand in a test, an em dash in visible text, a finding's identifier cited in the code. A rule that only an audit enforces comes back with the next feature.

- **The tool that owns the language first.** An oxlint rule for TS and TSX (the `guards/*` plugin of reactony §8), a PHPStan rule when the check needs types. What neither reaches, text in Twig, a rule across file kinds, a comment, goes into `check-mechanical`.
- **One script for every project of the stack**, in `dev-standards` (`symfony-react/check-mechanical/`, its README says how a project calls it), with its rules and their tests. A project's `bin/check-mechanical` only calls it, through the same relative path as the `docs/` symlinks. No project keeps its own copy, rule list or config file: copies diverge (two of them had, at 499 and 669 lines), and a rule worth having in one project of the stack is worth having in all of them. A rule that holds for one project only does not belong in the script.
- **Two kinds of rule.** A file rule reads every line of the files it sees. An addition rule reads only the lines added since the merge base. A new rule starts as an addition rule, so it refuses new occurrences without turning every project red on its old stock, and becomes a file rule once each project has cleaned that stock.
- **An exception lives in the code, with its reason**, never in a list: `check-mechanical-ignore <rule>: <reason>` on the line above, or in the first three lines of a file for the whole file (the prompts sent to a language model, whose punctuation changes the answers). It goes away with the code it covers; one without a reason, naming an unknown rule or covering nothing any more is refused like an occurrence.
- **No folder is out of reach.** Old code, a feature waiting to be replaced, a page nobody visits: the rules apply to all of it, and what they find gets fixed. What every project shares is skipped by the script itself: `docs/gap-analysis.md`, which quotes the deviations, `data/`, which holds imported datasets and sources quoted as they are (prefectoral orders, official texts) rather than the project's prose, the shadcn registry components, the generated code (`assets/lib/api/`, `openapi.yaml`), `vendor/`, `node_modules/` and the lockfiles.
- **Where it runs**: the pre-commit hook on the staged files, in their staged version, and `bin/ci-local` on every tracked file. `bin/ci-local` is the gate; the hosted CI can clone `dev-standards`, which is public, if it runs it too.
- **Where rules come from**: every finding of `/gap-code` or `/review-diff` that reduces to a pattern, added to the shared script in the same pull request that fixes it, with a test that feeds it a violating file and a clean one.

### When to run `/quality` during a session

In an AI-assisted dev session, run `/quality` **before declaring a task finished** whenever code changed. The pre-commit hook stays the final net, not the first resort.

---

## 15. What to create when

| Need | Where it goes |
|--------|-------------|
| Business rule, condition, validation | `Domain/MyContext/MyRules.php` |
| Finite set of values | `Domain/MyContext/MyEnum.php` (PHP enum) |
| Large reference data | `Domain/MyContext/MyData.php` |
| Pure calculation (data as parameters) | `Domain/MyContext/MyCalculator.php` |
| Calculation that needs data (a repo) | `Service/MyService.php` → calls the Calculator |
| Entity → JSON serialization (simple) | `#[Groups]` on the entity |
| Entity → array transformation (complex) | `Service/MyFormatter.php` |
| Lookup-based resolution | `Domain/MyContext/MyResolver.php` |
| Business error | `Domain/MyContext/Exception/MyException.php` |
| Reused or complex orchestration | `Service/MyHandler.php` |
| API payload (subset of an entity) | `Dto/MyPayload.php` + `#[Map(target:)]` + `ObjectMapper` |
| API payload (no entity) | `Domain/<Context>/MyPayload.php` (business exchange) or `Dto/` (technical) + `#[MapRequestPayload]` |
| GET filters | `Dto/MyFilterDto.php` + `#[MapQueryString]` |
| Authenticated external API | `Api/MyServiceApi.php` |
| Scraping / export / upload | `Service/My*Handler.php` |
| Query on an entity | `Repository/MyRepository.php` |
| Complex entity creation | `Factory/MyFactory.php` |
| HTTP route | `Controller/MyController.php` |
| Auth form (login, registration, password) | `Form/MyFormType.php`; any other form is a React island (reactony principle 6) |
| Scheduled job | `Command/MyCommand.php` + `#[AsCronTask]` |
| Async external call | `Message/MyMessage.php` + `MessageHandler/MyHandler.php` |
| API route security | `#[IsGranted('ROLE_USER')]` on the method or class |

---

## 16. Messenger: async external calls

Calls to external services (Hubspot, Discord, Slack, emails) are dispatched asynchronously through Symfony Messenger. The controller dispatches a message DTO and the worker consumes it in the background.

### Transport

Doctrine (PostgreSQL, the `messenger_messages` table). The `SendEmailMessage`, `ChatMessage` and `SmsMessage` messages stay **sync**, because their templates receive Doctrine entities that don't serialize. An SMTP `MAILER_DSN` therefore sets `?timeout=10` (8.2): a synchronous email otherwise holds the request up to PHP's `default_socket_timeout`, 60 s.

### Message: the DTO

A `final readonly class` holding **scalars** only (int, string, bool). No entity, no complex object: the message has to be serializable.

```php
namespace App\Message;

final readonly class SyncProfileToHubspot
{
    public function __construct(
        public int $userId,
    ) {}
}
```

### Handler: the execution

`#[AsMessageHandler]` + a `final readonly class`. The handler reloads the entity from the DB by its ID, **checks it still exists** (it may have been deleted between dispatch and processing), then calls the existing services.

```php
namespace App\MessageHandler;

use App\Message\SyncProfileToHubspot;
use App\Repository\UserRepository;
use App\Service\HubspotSyncHandler;
use Symfony\Component\Messenger\Attribute\AsMessageHandler;

#[AsMessageHandler]
final readonly class SyncProfileToHubspotHandler
{
    public function __construct(
        private UserRepository $userRepository,
        private HubspotSyncHandler $hubspotSyncHandler,
    ) {}

    public function __invoke(SyncProfileToHubspot $message): void
    {
        $user = $this->userRepository->find($message->userId);
        if (!$user) {
            return;
        }

        $this->hubspotSyncHandler->handleProfileUpdate($user);
    }
}
```

### Dispatching from the controller

Always **after** the persist and flush, so the entity is in the DB when the handler reloads it.

```php
$entityManager->flush();
$bus->dispatch(new SyncProfileToHubspot($user->getId()));
```

### Special case: a deleted entity

If the entity will be deleted right after the dispatch, pass the data you need as scalars (the email, say) rather than the ID.

### Retry and failed

3 retries with exponential backoff (1s, 2s, 4s). After 3 failures the message goes to the `failed` transport. CRITICAL errors surface in Sentry. The handler logs nothing it rethrows: the final rejection is the one event (Logging & Sentry, « A log level describes the fault »).

**Decoding** failures (a corrupted message, a renamed class) go through the retry/failed pipeline too. For high volumes, `messenger:consume --fetch-size=N` fetches in batches.

### Routing (`config/packages/messenger.yaml`)

```yaml
routing:
    Symfony\Component\Mailer\Messenger\SendEmailMessage: sync
    Symfony\Component\Notifier\Message\ChatMessage: sync
    'App\Message\*': async
```

### Monitoring: `zenstruck/messenger-monitor-bundle`

The `failed` transport only keeps what failed for good. The monitor bundle records every
consumed message, with its duration, its retries and its failure, in a `processed_messages`
table: that history is what `/check-logs` reads to tell a flaky handler from a broken one.

```bash
composer require zenstruck/messenger-monitor-bundle
```

1. An entity extending the bundle's model, read-only, on the `processed_messages` table:

    ```php
    #[ORM\Entity(readOnly: true)]
    #[ORM\Table('processed_messages')]
    class ProcessedMessage extends \Zenstruck\Messenger\Monitor\History\Model\ProcessedMessage
    {
        #[ORM\Id, ORM\GeneratedValue(strategy: 'IDENTITY'), ORM\Column]
        private ?int $id = null;

        public function id(): ?int { return $this->id; }
    }
    ```

2. `zenstruck_messenger_monitor.storage.orm.entity_class: App\Entity\ProcessedMessage`, then
   a migration. Each bump of the bundle can change the table (0.7 turns `description` into
   `text`, 0.8 adds `message_id`, `correlation_id`, `causation_id` and `input`): read its
   `UPGRADE.md`, and migrate before restarting the workers. 0.9 changes no table but serves
   the dashboard's CSS and JS from the bundle, so `assets:install` (Flex's `auto-scripts`)
   must run at deploy, and its layout no longer loads htmx.
3. **Purge daily**, or the table grows with every message. The commands belong to the
   bundle, so they cannot carry `#[AsCronTask]` (§17): schedule them as `RunCommandMessage`
   in the app's schedule.

    ```php
    #[AsSchedule]
    final class MonitorPurgeSchedule implements ScheduleProviderInterface
    {
        public function getSchedule(): Schedule
        {
            return (new Schedule())->add(
                // one month kept by default; scheduled runs are purged separately, keeping 10 per task
                RecurringMessage::cron('30 4 * * *', new RunCommandMessage('messenger:monitor:purge --exclude-schedules')),
                RecurringMessage::cron('35 4 * * *', new RunCommandMessage('messenger:monitor:schedule:purge')),
            );
        }
    }
    ```

The bundle also ships a dashboard (workers, transports, schedules, history). Mount it
behind `#[IsGranted('ROLE_ADMIN')]` like any admin route. Since 0.8 its retry, remove and
trigger actions require CSRF protection (`symfony/security-csrf`,
`framework.csrf_protection`) and throw a configuration error without it; on a stateless
app, list `zenstruck_messenger_monitor_remove`, `zenstruck_messenger_monitor_retry` and
`zenstruck_messenger_monitor_trigger` in `csrf_protection.stateless_token_ids`.

---

## 17. Scheduler: observable crons

Crons are declared directly on the commands with `#[AsCronTask]`. No shell scripts, no `cron.json`.

```php
#[AsCronTask('0 3 * * *', timezone: 'Europe/Paris')]
#[AsCommand(name: 'app:analytics', description: 'Daily analytics')]
class AnalyticsCommand
{
    public function __invoke(SymfonyStyle $io): int
    {
        ini_set('memory_limit', '4096M');
        // ...
        return Command::SUCCESS;
    }
}
```

A scheduled command that asks a question (`confirm()`, `ask()`) passes `arguments: '--no-interaction'` in its `#[AsCronTask]`: the scheduler runs it as a `RunCommandMessage` whose input stays interactive, so the question reads the worker's empty STDIN, takes the default and the command exits 0 having done nothing, with nothing in Sentry.

`#[AsCronTask(env: 'prod')]` reads `APP_ENV`, which is `prod` on preprod too: a production-only task stays gated by `CC_ENV`.

The scheduler is consumed by the same worker as Messenger (the `scheduler_default` transport). Errors surface in Sentry and the Symfony logs, once, as below.

For memory-hungry commands, use `ini_set('memory_limit', ...)` inside the command rather than a PHP CLI flag.

### A cron reports its failure once, by throwing

A command carrying `#[AsCronTask]` runs as a `RunCommandMessage` on the scheduler transport.
An exception it throws, or a non-zero exit code, becomes a `RunCommandFailedException`, which
Messenger logs once at CRITICAL (`SendFailedMessageForRetryListener`): that reaches Sentry
and the alert mail. So a cron that fails **logs nothing itself and throws an exception
carrying the cause**, with `previous` when there is one.

- Returning `Command::FAILURE` gives an event that only says « exited with code 1 ».
- Logging an `error` before failing gives two events for one failure.
- A fault an API client already logged (Logging & Sentry) is not logged again.
- **A batch keeps going past an item that fails**, flushes what succeeded, and throws a
  summary at the end. An upstream outage (`ExternalApiUnavailableException`) stops the loop at
  the first item, since every following one would fail the same way.
- A task whose upstream has known outages may log a `warning` on a first failure and
  dispatch a new attempt some hours later; the failure of that attempt is reported once,
  like any other.

Two other reporters have to stay quiet for « once » to hold:

- **The console's own `ErrorListener`**, which logs the command's exception at CRITICAL
  on the `console` channel while `RunCommandMessageHandler` runs it in the worker. A
  decorator of `console.messenger.execute_command_handler` stops `console.error` just
  before that listener (priority -127, the listener sits at -128) for the duration of the
  command, unless the message sets `catchExceptions`, in which case the console's log is the
  only one that carries the cause. A command run by hand still logs as before.
- **sentry-symfony's Messenger listener**, off as above; the tag listener also sets a
  `cron.command` tag from the message's input.

A test sends a failing `RunCommandMessage` through the worker and counts the Sentry events:
one.

### A cron that stops running is seen by its check-in

An exception reports a run that failed; nothing reports a run that never came (a worker
down, a schedule lost in a deploy). `sentry.scheduler.enabled: true` (sentry-symfony ≥ 5.18)
sends a check-in for every recurring message of the Scheduler, with its crontab or interval, so
Sentry opens an issue on a missed run. A `SentryMonitorStamp` names a task's monitor when
the generated slug says nothing, and `excluded_messages` lists what nobody would act on. A failed run also opens the monitor's own issue next to its exception's
event: the exception carries the cause, the monitor the history of runs.

---

## 18. Forbidden anti-patterns

Hard rules, everywhere. If you find them in existing code, that code is to refactor, not to copy.

**Controller / Route**
- An `/api/` route without `format: 'json'`: the 422s go out as HTML and the frontend cannot parse them
- An `/api/` route without `#[IsGranted]` on the method or the class
- `$request->get()`: removed in Symfony 8. Use `$request->query`, `$request->request`, `$request->attributes`, or the mapping attributes
- Controllers extending `AbstractController` directly and typing `getUser()` as `UserInterface`: write an `AbstractAppController` returning the typed `User` entity and extend it everywhere
- A GET that writes: POST with a CSRF token, a third party's imposed GET going to the accepted deviations with its reason
- A route parameter without `requirements`: a forged URL turns into a 500 instead of a 404
- A 200 `{ok: true}` for a success with nothing to return: 204
- A listener `priority` explained by a comment naming its neighbour, the firewall included: `before:` / `after:`

**Domain / Service**
- A `Domain/` class that **injects (in its constructor)** a Repository, EntityManager, HttpClient, Logger, Filesystem, another Service, an `Api/` class or `UrlGeneratorInterface`: Domain receives its data as parameters. Framework attributes (`Assert`, `OA`, `Groups`) stay allowed.
- A Calculator reaching into a repository: extract the fetch into `Service/`, the Calculator stays pure
- A Service holding nothing but a pure business rule: move it to `Domain/`
- An interface over a service with a single implementation: no pre-emptive abstraction
- A ValueObject, Aggregate or other DDD ceremony with no concrete justification

**DTO / Payload**
- An allowlist DTO (`ObjectMapper`) with a `constructor`, `= null`, or `readonly` properties: it breaks partial mapping (fields absent from the JSON must stay **uninitialized**)
- A GET filter read through `$request->query->get()` instead of a DTO + `#[MapQueryString]`
- A file upload through `$request->files->get()`: use `UploadedFile` in the `#[MapRequestPayload]` DTO (SF 8.1, flat DTO) or `#[MapUploadedFile]` with the `Assert` constraints
- An `Assert\Image` without `mimeTypes`: it accepts SVG
- A password bounded by `Length(max:)` in characters: the hasher counts bytes (`countUnit: Assert\Length::COUNT_BYTES`)

**HttpClient / external API**
- `new RetryableHttpClient($client)` inside a service: retry is configured at the DI level (`scoped_clients` + `retry_failed`)
- A `while ($attempts < $max)` loop around a `$client->request()`: same, that is the DI layer's job
- A public endpoint (login, autocomplete, upload, password reset) without `#[RateLimit]` (a manual `RateLimiterFactory` only for complex custom keys)

**Command**
- `extends Command` + `protected function execute()`: the invokable pattern is mandatory, so no `extends`, `#[AsCommand]`, logic in `__invoke()`, typed parameters with `#[Argument]` / `#[Option]`
- `getDefaultName()` / `getDefaultDescription()`: removed in SF 8, use the named arguments of `#[AsCommand]`
- A cron declared in a shell script or a `cron.json`: use `#[AsCronTask]` on the command

**Entity / Doctrine**
- A `@var` / `@param` / `@return` PHPDoc duplicating a native PHP type already present: PHP-CS-Fixer removes it
- A `Collection` property without its generic (`Collection<int, Entity>`): PHPStan cannot infer the type in a loop
- Mutable `DateTime`: use `DateTimeImmutable`
- `#[ORM\Column(type: 'string')]` on a `string`-typed property: redundant since Doctrine ORM 3 (TypedFieldMapper). An explicit type only when PHP isn't enough (`text` vs `string`)

**Logging / Sentry**
- `logger->error()` for a non-blocking anomaly (flaky upstream, successful retry): use `warning` (Sentry only picks up from `ERROR`)
- An `ignore_exceptions` that is too broad (all of `HttpException`, say): ignore the precise class
- Catching and rethrowing a `RuntimeException` that only wraps the original without adding information

**Messenger**
- A message carrying a Doctrine entity, an `UploadedFile` or a callable: fragile serialization, keep to scalars (an ID plus a reload in the handler)
- A handler assuming the entity still exists: reload through the repository and `if (!$entity) return`
- Dispatching **before** the `flush()` of the entity concerned: the handler will read before the DB is up to date

**Tests**
- A test pointing at a production or staging DB: `tests/bootstrap.php` must refuse it by pattern-matching `DATABASE_URL`
- A test hitting a real external API: mock at the DI level with `MockHttpClient`
- A refactor over 500 lines with no test on the existing behaviour: write the safety net **before** touching anything
- A snapshot test on a full render: it breaks on any class change and carries no useful signal
- A 422 asserted on its status alone, or an absence asserted without the response status and a positive control

---

## 19. Deploying on CleverCloud

**A push deploys.** The GitHub integration maps a branch to an application: `main` goes to
production, `preprod` to preproduction. There is no separate deploy step, so pushing `main`
is a production release, immediately. To validate on preproduction first, push `preprod`
and only merge `main` afterwards.

Each project's `AGENTS.md` carries its own aliases and application IDs. Follow a deploy
with `clever activity --app <ID>` (the `--alias` form does not resolve from the working
directory when the app is not linked); the shared `deploy` script
(`symfony-react/deploy/`) pushes and follows that way, reading the ID from `.clever.json`.
Read a build with
`clever logs --alias <alias> --since <ISO> --until <ISO>`. Always bound `--until`: without
it the command streams and hangs.

### `COMPOSER_AUTH` is not optional

The builder runs `composer install` with source fallback disabled, so an unauthenticated
GitHub dist download failing (504 on `api.github.com`, 429 on `codeload`) fails the whole
build in seconds. Set
`COMPOSER_AUTH={"github-oauth":{"github.com":"<fine-grained PAT>"}}` on every application.
Read access to public repositories is enough. When the token expires, deploys start
failing the same way again, so it is worth suspecting early.

Production stays on the previous version while a deploy fails, so a failed build is not an
outage. `clever restart --alias <alias>` redeploys the same commit, which is the right
reflex for a transient failure. Two signatures worth recognising: cascading 429s from
GitHub (check its status page before reading your own diff), and build logs stopping dead
mid-`pnpm install` with no error line, which is the builder being killed, not your code.

### Sessions in the database set their own lifetime

A deploy starts a fresh instance, so sessions live in PostgreSQL (`PdoSessionHandler`).
That handler refuses on read any session idle longer than `session.gc_maxlifetime`, and
Clever's php.ini leaves it at 1440 s: a user 24 minutes on a long form is logged out and
their save comes back 401. Set `framework.session.gc_maxlifetime` (four hours covers a
form filled in one go and a lunch break) with a test that pins it. Seen on three projects.

### The post-build hook, and where a data back-fill goes

The post-build hook lives in one of two places, and a project says which in its
`AGENTS.md`:

- **A versioned `clevercloud/post_build.sh`**, named by `CC_POST_BUILD_HOOK`. It is
  reviewed with the code, identical on every application, and a one-off step leaves with the
  commit that removes it.
- **The commands written in the `CC_POST_BUILD_HOOK` variable itself**, on each
  application, outside the repository: read it with
  `clever env --alias <alias> | grep CC_POST_BUILD_HOOK`, for every application. A step a
  deploy needs is added to each application's variable before that deploy and taken out of
  each once it has run; left in, it runs again at every deploy.

Either way, the hook regenerates the SDK, builds the front and applies the schema. A data
back-fill is a one-shot `app:*` console command, wired into the hook **before** the
schema-update line when the data has to be fixed while the columns still have their old
type. Each one carries a comment saying when it becomes a no-op and can be removed.

Idempotent, always: the hook runs on every deploy.

The hook's commands are chained, so a failing one **fails the deploy**. The classic case
is making a column non-nullable while production still holds NULL rows: the schema update
refuses, and the deploy stops. Back-fill first, in the same hook, above the schema line.

Reading `clever activity`: the `OK` appears **before** the commit hash on the line, so a
shell pattern written as `*<sha>*OK*` never matches. Match the sha, then the status.

### SQL in production: read-only `psql`, never `dbal:run-sql`

A query on a production database goes through `psql` on the application's instance, in a
read-only session, through the script the project documents (a private `prod-sql` skill
on the developer's machine, which sends the SQL file encoded so its quotes survive the
shell). Never `clever ssh … php bin/console dbal:run-sql`: the least typo in it is a console
exception logged at CRITICAL, which reaches Sentry and the alert mail and reads as a
production incident, where a `psql` error stays in the terminal. A write is a transaction
dry-run first (`begin; … rollback;`), shown, then committed on the user's go. A console
command run there goes through `clever ssh --alias <alias> --command 'cd "$APP_HOME" &&
php bin/console <command>'`: without `--command` the shell has no environment, and a
command gated on the environment silently does nothing.

### An environment variable set on the app wins over `.env`

A feature can be correct in code, correctly deployed, and still invisible in production
because a CleverCloud variable diverges from the committed `.env`. The failure is silent
when the value is a URL carrying a query parameter that the code depends on. When
something works locally and returns empty in production, diff `clever env --alias <app>`
against `.env` before reading the code again. After changing one, restart: a filesystem
cache pool survives otherwise.

### The platform kills idle database connections

CleverCloud's TCP edge drops a Postgres connection left silent for roughly 5 to 15
minutes, even while the application is busy doing something else, an API call for
instance. The next query then fails on "SSL error: unexpected eof while reading" or "no
connection to the server", which crashes a Messenger worker. Three layers, in order of
what they cover:

1. `idle_connection_ttl: 30` in `doctrine.yaml`, for the idle time between requests.
2. A listener closing the connection every 60 seconds while the **worker** is idle.
3. A listener pinging with `SELECT 1` after every handled or failed message, at a priority
   above the retry listener, closing a dead connection. This is the one that covers a
   connection killed **during** a long message, and it also resets stale transaction
   nesting.

A long command that tunnels through an external API needs the same care by hand: close the
connection before the query that follows a long API stretch.

Watch the amplification: a worker wrapper that restarts every 5 seconds turns a
one-minute database outage into a dozen Sentry events.

### Converting `SERIAL` to `IDENTITY` orphans the sequence

Schema update converts a legacy `SERIAL` column to `GENERATED BY DEFAULT AS IDENTITY`, and
Postgres creates a **fresh** sequence, suffixed `_id_seq1`, starting at 1, on a table that
already holds higher ids. The next insert then collides with an existing row, surfacing in
production as a `UniqueConstraintViolation` on the primary key. A one-shot `setval` fixes
the day, an `app:sync-identity-sequences` command wired into the hook keeps it fixed
across later schema updates.
