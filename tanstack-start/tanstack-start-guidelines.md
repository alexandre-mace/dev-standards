# TanStack Start Guidelines: apps where the interface is the product

> Dashboards, internal tools, simulators, products.
>
> **Last watch: 26 December 2026** (`/gap-sota`), start from this date on the next run.

| Tool | Version | Notes |
|---|---|---|
| TanStack Start | 1.170 | Stable since 1.169.0 (12/10/2026), and the docs say so, Convex's too. Pin exact versions and read the changelog before bumping. Moving from 1.168 goes through the official migration guide from the RC. **Floor 1.168.60** on the 1.168 line: before it, an unauthenticated attacker could make a server-function response run script on the app's domain (GHSA-qx66-fv34-fjm8, CVSS 9.3). 1.168.51 had already hardened URL handling against open redirects (protocol allowlist on links and redirects, `isAbsoluteUrl` removed, configured `origin` values without a path or trailing slash) |
| TanStack Router | 1.172 | The framework's real core. Floor 1.170.34, the same URL hardening as Start |
| TanStack Query | 5.108 | |
| TanStack Form | 1.33 | |
| Convex | 1.52 | Optional. The backend when the app needs one, bridged to Query by `@convex-dev/react-query`. Node 22 or later since 1.49. 1.46 puts `.optional()` on every validator, which changes type compatibility between Convex versions: one `convex` version across the workspace. **Floor 1.48**: before it, the CLI's local and anonymous deployments let a website the developer visits run code on their machine (DNS rebinding, GHSA-qw8j-4xj7-6f28). **`convex-helpers` floor 0.1.132**: before it, stream and paginator cursors leave their index range (GHSA-g5c8-w9fp-h5vm) and ID-only calls bypass the default-deny row-level security (GHSA-wpxp-gqx6-4p5w) |
| Clerk | `@clerk/tanstack-react-start` 1.8 | Optional. First-class support when the app has accounts. **Floor 1.7.12**, which requires `@clerk/backend` 3.28: below it, an instance that issues OIDC ID tokens accepts one as a session token (GHSA-wpqf-h9rq-rg73). 1.7 requires a `src/start.ts`, which switches off Start's default CSRF protection: see §3 bis. 1.6 drops keyless mode: without `VITE_CLERK_PUBLISHABLE_KEY` and `CLERK_SECRET_KEY` the dev server throws, so a new project runs `npx clerk@latest init` first |
| Better Auth | 1.7 | Only for data that must stay in France (§2). **Floor 1.7.31**, whose release notes fix, with no advisory, the captcha plugin skipping its checks when the auth path comes from `baseURL` or `BETTER_AUTH_URL`, and sessions opened through an API key outliving the key's deletion. 1.7.7 had closed an OAuth state replayable as a magic link to sign in as another user (GHSA-965c-763c-88jm, critical), and the same through the OAuth proxy (GHSA-r4xp-prcw-77qf) |
| Drizzle ORM | 0.45 | Same exception. **Floor 0.45.2**: before it, SQL identifiers were not escaped properly (GHSA-gpj5-g38j-94v9) |
| Nitro | 3 | Same exception, the `--deployment nitro` target. **Floor 3.0.26122300**, the first stable release: the CLI may still scaffold a release candidate, bump it. Up to 3.0.260903-beta, a non-GET request to a route with a `cache` or `swr` rule skipped the middleware, the authentication one included (GHSA-g68v-xwhh-ccp5). The number after `3.0.` is a date, so a `^3` range takes every release: pin it exactly. **Node floor 26.15.1** on the Clever instance (`CC_NODE_VERSION`): before it, a malformed nested JSON body crashes `JSON.parse()`, and was shown to run code (CVE-2026-143945, critical) |
| Zod | 4.6 | **Floor 4.6.6**: before it, a large array against an array schema with no length limit runs the validating process out of memory (GHSA-mrhx-c7xc-m3w5, high); 4.5 already ran out of memory on some recursive schemas |
| Vite | 8.4 | **Floor 8.3.7** (a remote code execution on a dev server exposed to the network, 10/11/2026, see `symfony-react/reactony.md` §6). With `@vitejs/plugin-react` 6.1+ for the native React Compiler path |
| Tailwind | 4.3 | PostCSS, no `tailwind.config` |
| Biome | 2.6 | Lint and format |
| oxlint | 1.99 | The React Compiler rules only, which Biome does not port: `react/react-guidelines.md` §2 |
| Vitest / Playwright | 5.1 / 1.66 | Vitest floor 5.0.5, and the migration notes, in `symfony-react/reactony.md` §9; 5.1.1 for Start's Vite plugin in the Vitest config (§5) |
| Hosting | Vercel | Build output is portable, it can move elsewhere unchanged |

## What this file covers

Apps whose value is what the user does. The fork with `next/` is decided when the project starts, on one testable question: would rendering on the server ship less JavaScript to the browser? If yes the pages are content and belong in `next/`; if no, the server-first model is a tax paid for nothing.

Both frameworks have Server Components. What differs is the default: Next is server-first until you write `use client`, Start is client-first and you opt in with `renderServerComponent()`. Start's are still experimental, so if RSC is central to the project, that settles it in favour of `next/`. A project that tries them anyway needs the React server packages at 19.3.1 or later (GHSA-xqc2-xf4c-x3h3, remote code execution).

**If the app needs no SSR, no server functions and no streaming at all**, the TanStack docs recommend dropping Start for **TanStack Router alone**, as a SPA.

**Mixed project**: a marketing landing plus an app is one project with two audiences. Serve the landing statically and keep the app here, rather than splitting the repo.

**React itself is documented once**, in `react/react-guidelines.md`: React 19, the
compiler, shadcn and Base UI, the test doctrine. This file carries what is specific to
the stack.

## Playbook

- **A screen**: a file under `src/routes/`, its state in the URL through `validateSearch`, its data through a `loader` that goes via the Query client.
- **A filter, a tab, a pagination**: extend the route's Zod search schema. Never a `useState` for something a user would want to share as a link.
- **Reading server data**: a Convex query through `@convex-dev/react-query`, consumed with `useSuspenseQuery` so fetching starts during SSR.
- **Writing server data**: a Convex mutation. Nothing else touches the database.
- **A one-off server-side operation** (a third-party call, a secret): a server function, not an API route.
- **A form**: TanStack Form with a Zod schema, and the server validates with that same schema: a Convex mutation built with `zCustomMutation` from `convex-helpers/server/zod4`, or a server function's `.validator()`.

## Current patterns

**Typed search params.** The schema lives on the route, so both reads and links are checked at compile time: rename a field and every link that used it fails to build.

```tsx
export const Route = createFileRoute('/shop/products')({
  validateSearch: z.object({
    page: z.number().default(1),
    sort: z.enum(['newest', 'price']).default('newest'),
  }),
})

const { page, sort } = Route.useSearch()
<Link from={Route.fullPath} search={(prev) => ({ page: prev.page + 1 })}>Next</Link>
```

**Server functions** are typed RPC, validated at the boundary and callable from a loader or a component.

```tsx
export const getUser = createServerFn({ method: 'GET' })
  .validator(z.object({ id: z.string() }))
  .handler(async ({ data }) => db.user(data.id))
```

Call them directly in a `loader`, or through `useServerFn()` in a component.

**React Compiler enabled**, so no hand-written `useMemo`, `useCallback` or `React.memo`. On Vite the native Rust path is roughly ten times faster than the Babel plugin, and needs `oxc-transform-react` as an optional peer:

```ts
plugins: [react({ compiler: true })]
```

The plugin still marks it experimental, so the Babel path (`reactCompilerPreset()` through `@rolldown/plugin-babel`) remains the stable fallback. Its lint rules run through oxlint, next to Biome: `react/react-guidelines.md` §2.

**Loaders feed the Query cache** rather than fetching in a component. A route then renders from cache and revalidates, instead of blocking on a waterfall.

**`useSuspenseQuery` for anything server-rendered.** The browser client resumes the live Convex subscription afterwards with no loading flash. Subscriptions stay alive 5 minutes after unmount (`gcTime`): lower it deliberately, not by accident.

**React 19, same as everywhere else.** These are stable and apply here unchanged:
`<Activity mode="visible|hidden">` to keep a hidden panel's state instead of unmounting
it, `useOptimistic` for a mutation the user should see land instantly, `useEffectEvent`
to read props inside an Effect without listing them as dependencies, and `use()` to read
a promise or a context during render.

## 1. Scaffolding

```bash
pnpm dlx @tanstack/cli@latest create <name> --framework React --toolchain biome --deployment vercel \
  --add-ons convex,clerk,tanstack-query,form,compiler --no-examples --non-interactive
```

`pnpm create @tanstack/start` is deprecated since September 2026, the CLI says so itself. Drop the add-ons the app does not need. The generated `package.json` declares the TanStack packages as `latest` and no `packageManager`: pin every dependency to its exact installed version (`pnpm add -E`, or the CLI's `pin-versions` command) and add `packageManager` before the first commit (pnpm's floor: `react/react-guidelines.md` §4). The `compiler` add-on wires the Babel path (`reactCompilerPreset` through `@rolldown/plugin-babel`), the stable fallback; moving to `react({ compiler: true })` is a deliberate change, not a default.

TypeScript strict, Biome for lint and format. Commit the generated route tree.

## 2. Rules

- **The router is the framework.** Parsing `URLSearchParams` by hand means you left the rails.
- **Server state is not client state.** TanStack Query owns anything that comes from the server. Zustand is for genuinely global client state (a theme, a sidebar, a wizard in progress), never as a cache.
- **Server functions instead of endpoints.** Write an API route only for a real external consumer.
- **When the app needs a backend, it is Convex.** Schema, queries, mutations and actions live in TypeScript next to the app, which is what lets an agent work across the seam. Data migrations go through `@convex-dev/migrations`, never a hand-rolled `take(n)` loop. An app that stores nothing needs none of this.
- **Data that must stay in France** is the one exception: Clever Cloud in Paris, PostgreSQL through Drizzle, Better Auth for accounts, scaffolded with `--deployment nitro --add-ons better-auth,drizzle`.
- **Validate at the boundary, once**, with Zod. The inferred type flows from there.
- **If there are accounts, guard them in a layout route**, never leaf by leaf. Clerk by default, Better Auth when self-hosting is required, never both.
- **One library per job.** One form library, one validation library, one auth provider.

## 3. Convex, end to end

Skip this section when the app stores nothing. When it does, the whole seam is four
files, and nothing else touches the database.

**The schema** declares the tables and their indexes:

```ts
// convex/schema.ts
import { defineSchema, defineTable } from "convex/server";
import { v } from "convex/values";

export default defineSchema({
  tasks: defineTable({
    title: v.string(),
    done: v.boolean(),
    ownerId: v.string(), // the owner's identity.tokenIdentifier
  }).index("by_owner", ["ownerId"]),
});
```

**A query reads, a mutation writes**, both validating their arguments at the boundary. The owner
comes from the session, never from the arguments: an `ownerId` the client sends is one the client
chose.

```ts
// convex/tasks.ts
import { query, mutation } from "./_generated/server";
import { v } from "convex/values";

export const listMine = query({
  args: {},
  handler: async (ctx) => {
    const identity = await ctx.auth.getUserIdentity();
    if (!identity) throw new Error("Unauthenticated");
    const tasks = await ctx.db.query("tasks")
      .withIndex("by_owner", q => q.eq("ownerId", identity.tokenIdentifier)).collect();
    return tasks.map(({ _id, title, done }) => ({ _id, title, done })); // fields, not rows (§3 bis)
  },
});

export const setDone = mutation({
  args: { id: v.id("tasks"), done: v.boolean() },
  handler: async (ctx, args) => {
    const identity = await ctx.auth.getUserIdentity();
    if (!identity) throw new Error("Unauthenticated");
    const task = await ctx.db.get(args.id);
    if (task?.ownerId !== identity.tokenIdentifier) throw new Error("Forbidden");
    await ctx.db.patch(args.id, { done: args.done });
  },
});
```

**The bridge to Query is wired once**, and every read then goes through the Query cache:

```ts
const convex = new ConvexReactClient(import.meta.env.VITE_CONVEX_URL);
const convexQueryClient = new ConvexQueryClient(convex);
const queryClient = new QueryClient({
  defaultOptions: { queries: {
    queryKeyHashFn: convexQueryClient.hashFn(),
    queryFn: convexQueryClient.queryFn(),
  }},
});
convexQueryClient.connect(queryClient);
```

The app sits inside both `ConvexProvider` and `QueryClientProvider`.

**Reading and writing from a component:**

```tsx
const { data } = useSuspenseQuery(convexQuery(api.tasks.listMine, {}));

const toggle = useMutation({ mutationFn: useConvexMutation(api.tasks.setDone) });
```

`useSuspenseQuery` so the fetch starts during SSR; the browser client then resumes the
live subscription with no loading flash. `useConvexMutation` is Convex's own `useMutation`
re-exported, passed as the `mutationFn`.

**The rest of the seam**: an index for every query filter, since a `.collect()` without
one scans the table. Data migrations through `@convex-dev/migrations`. Tests with
`convex-test` on the functions, which is where the business logic lives.

## 3 bis. Security

The framework makes the client and the server look like the same file, which is exactly what makes
the boundary easy to lose sight of.

**A server function is a public endpoint.** It compiles to a route anyone can call with any payload.
Guarding the route that renders the UI guards nothing: the check belongs **inside** the function. The input is
validated by the function's own validator (`args` on Convex, `.validator()` on a server function),
which runs before the handler; the handler then checks the session, then the authorization for the
specific object it names. On Convex, `ctx.auth.getUserIdentity()` comes first, and an identity is not
an authorization: the ownership of the document still has to be checked.

**The session is not in `context` by default.** A server function's `context` starts empty and holds
only what a middleware put there, so a handler that reads `context.userId` without one reads
`undefined` and the guard guards nothing. The middleware reads the session and hands it down, then
the functions that need it declare it:

```ts
const authenticated = createMiddleware({ type: 'function' }).server(async ({ next }) => {
  const { userId } = await readSession()
  if (!userId) throw new Error('Unauthenticated')
  return next({ context: { userId } })
})

createServerFn({ method: 'POST' }).middleware([authenticated]).handler(async ({ context }) => …)
```

It is to server functions what the layout route of §2 is to screens: the session is checked once, in
one place, rather than leaf by leaf.

**A `src/start.ts` switches off the default CSRF protection.** Start installs its CSRF middleware on
server functions only when the app has no `src/start.ts`; the moment one exists, and Clerk ≥ 1.7
requires one for `clerkMiddleware()`, the protection is gone without a word. Register it first:

```ts
// src/start.ts
const csrf = createCsrfMiddleware({ filter: (ctx) => ctx.handlerType === 'serverFn' })

export const startInstance = createStart(() => ({
  requestMiddleware: [csrf, clerkMiddleware()],
}))
```

**A query that returns a whole document publishes it whole.** Convex sends what the function
returns, so select the fields rather than returning the row: an email, a hash, an internal note
travel otherwise. And an `internalQuery` or `internalMutation` is the only thing the client cannot
call, so anything not meant for the client is declared internal.

**What crosses to the browser.** Only a `VITE_`-prefixed variable belongs in the bundle, and it is
readable by anyone. Everything else is read in a server function or in a Convex environment
variable. A secret read in a file that also runs on the client is a secret published.

**Never `dangerouslySetInnerHTML` on anything a user can influence.**

**Rate limits at the edge of writes**, with `@convex-dev/rate-limiter`: sign-in, any public mutation,
anything expensive to call in a loop. And **headers**: a Content Security Policy,
`X-Content-Type-Options`, `Referrer-Policy`, `Strict-Transport-Security`, declared once.

## 4. UI

**Base UI**, whatever the project, with Tailwind 4 through PostCSS. Vega or Nova is a project decision: see `react/react-guidelines.md` §3.

A product with its own identity stops there: official shadcn CLI, no registry. That is the common case for an app.

A project that carries the shared identity adds the `@alexandremace` kit instead. A component fixed once is then fixed everywhere, so never modify `components/ui/` in a consumer: the change belongs in the kit, then propagates with `/propagate-kit`.

## 5. Quality and deployment

`pnpm build`, `pnpm test` and `tsc --noEmit` are the gate. Vitest for logic, Playwright for user journeys, and a new user-facing flow ships with its Playwright spec. This is an app, not a brochure: tests are not optional.

**The Vitest config inherits the app's `vite.config.ts`** (`mergeConfig`), Start's plugin included (Start ≥ 1.170, Vitest ≥ 5.1.1): the tests then run `createServerFn`, `createIsomorphicFn` and the server-only route options compiled as the app compiles them, for the client in jsdom and for the server in Node, instead of mocking them, and the React Compiler with them (`react/react-guidelines.md` §2). The route tree is generated once at start-up and never rewritten by a test run.

Pushing is deploying, on the same Vercel account as everything else. Group your pushes: the Hobby plan caps at 100 deployments per rolling 24 h across all projects, and retention is 30 days, so never rely on an old deployment URL as an archive. Known vulnerabilities fix themselves there as on a Next site (`next/next-guidelines.md` §7).

### Definition of Done

A screen or a feature is only done when every one of these is green:

- [ ] `/quality` passes: `pnpm build`, `pnpm test`, `tsc --noEmit`, the linter
- [ ] `/live-test` run: the golden path exercised in a browser, console and network clean
- [ ] A new user-facing flow ships with its Playwright spec
- [ ] Screen state a user would share as a link lives in `validateSearch`, not in a `useState`
- [ ] Every new server function validates its input with Zod at the boundary
- [ ] Nothing new under `components/ui/` when the project consumes the kit
