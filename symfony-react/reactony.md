# Reactony: the Symfony + React convention

> One source of truth, no duplication, one pattern.
>
> **Last watch: 26 December 2026** (`/gap-sota`), start from this date on the next run. Reference versions verified: React 19.3.1, React Compiler 1.0 (native plugin-react 6.1 path, see §7), @vitejs/plugin-react 6.4 / Vite 8.4 (Rolldown; **≥ 8.3.7**, security), Symfony Reprise 1.6 (see §6), symfony/ux 3.9 (**≥ 3.9.1**, security), TanStack Query 5.108, RHF 7.94 (v8 still in beta), Zod 4.6 (**≥ 4.6.6**, security), @hey-api/openapi-ts 0.99 (exact pin), Tailwind 4.3, shadcn (`Field` family; CLI 4.24, `cn` package), Vitest 5.1 (**≥ 5.0.5**, security, see §9), MSW 3.0 (see §9), Playwright 1.66, oxlint 1.99 (exact pin) with oxlint-tsgolint 7.1, Knip 6.58, TypeScript 7.1 (native; stable since 17 December, its API still needs the shim of §8).

**React itself is documented once**, in `react/react-guidelines.md`: React 19, the
compiler, shadcn and Base UI, the test doctrine. This file carries the Symfony seam.

## Routing: what to read for which task

Read the **Principles** (below) and the **anti-patterns (§10)** for every task; then only the sections that apply, not the whole file.

| Task | Sections |
|---|---|
| Display data (props, useQuery) | §1 Reading, §5 Pipeline |
| Form (create/edit) | §4 Form, §3 422 errors, §2 Writing |
| File upload | §2 (+ symfony-guidelines §4) |
| New endpoint consumed by React | §5 Pipeline, §2 Writing |
| New component / Twig mount | §6 Infra, §7 Conventions |
| "React or Stimulus/Turbo?" | §6 (When React, when Stimulus) |
| Perf / memoization / React Compiler | §7 (Performance) |
| Frontend tests | §9 Tests, §8 QA |
| Unsure about a pattern | §11 Summary |

## Principles

1. **PHP is the source of truth**: types and validation live on the entity
2. **Generated types and Zod v4**: from the PHP `#[Assert\...]`, never written by hand
3. **One form pattern**: RHF `Controller` + shadcn `Field` + Zod + `useMutation` (simple actions: `useMutation` + toast, see section 4)
4. **Entity or DTO**: the entity directly when the payload maps 1:1; a DTO when it is a subset of a large entity (security: allowlist, mapping through `ObjectMapper`) or when the payload has no matching entity
5. **Auth and security in Twig**: login, registration and password stay classic Symfony forms
6. **Every form is a React form**: a form, however simple, is a React island that follows Reactony, even on a page otherwise rendered by Twig: RHF + shadcn `Field` + generated Zod + SDK, on a JSON route documented for OpenAPI. No Symfony Form type and no hand-written HTML form, with two exceptions: the authentication forms of principle 5, and the forms Symfony or a bundle builds itself (EasyAdmin's CRUD forms, say). The read-only parts of a Twig page stay Twig
7. **SDK everywhere**: always use the generated SDK functions, uploads included (the SDK handles multipart through `formDataBodySerializer`)
8. **pnpm**: the frontend package manager
9. **React for interactivity, Stimulus for mounting only**: no new custom Stimulus controller, Turbo Drive disabled (see section 6)

---

## 1. Reading: Symfony → React

### At mount: Twig props

```twig
<div {{ react_component('MonComposant', {
    farm: farm|normalize('json', { groups: ['farm:read'] }),
    departments: getDepartments(),
}) }}></div>
```

`|normalize` (8.2) hands the island an array; `|serialize` would hand it a JSON string inside the JSON of the props.

**An internal URL is never written in an island.** Twig computes it with `path()` and
passes it as a prop, so a renamed route breaks at render instead of leaving a dead link.

- A parameter known only in the browser (a search result's slug, the id of a record just
  saved): Twig passes a template, `path('…', {slug: '__SLUG__'})`, that a small helper
  fills and encodes. A parameter with `requirements` (an integer id, a UUID) rejects the
  placeholder and `path()` throws in dev and test: generate the template with a Twig
  function that skips the check, rather than loosening the route.
- Links deep inside rendered editorial content: the island sets the routes in a context
  at its root, read by the link component.
- One exception, `navigator.sendBeacon`, which the SDK cannot emit. Type its argument as
  the union of the SDK's `…Data` types, which carry each route's literal URL, and build
  it with `client.buildUrl`: a renamed route still breaks `tsc` after `pnpm types`.

### Dynamic (filters, pagination): TanStack Query

`queryOptions()` are **auto-generated** by hey-api's `@tanstack/react-query` plugin (see section 5). No need to write them by hand:

```tsx
// Imported straight from the generated code
import { getResourceListOptions } from "@/lib/api";

const { data, isLoading } = useQuery({
  ...getResourceListOptions({ query: filters }),
});
```

On the Symfony side, filters are typed with `#[MapQueryString]` on a **DTO** (the one case where a DTO is justified: GET filters are not an entity):

```php
/** @return array<int, Farm> */
#[Route('/api/farms', methods: ['GET'], format: 'json')]
#[Serialize(context: ['groups' => ['farm:read']])]
public function list(#[MapQueryString] FarmFilterDto $filters = new FarmFilterDto()): array
{
    return $this->farmRepository->findByFilters($filters);
}
```

### Serialization (API → React)

By default, use the **Symfony Serializer + `#[Groups]`**, through `#[Serialize]` on the action (`symfony-guidelines.md` §3):

```php
#[Serialize(context: ['groups' => ['advert:read']])]
public function list(): array
{
    return $this->advertRepository->findPublished();
}
```

The `#[Groups]` on the entity control what gets exposed:

```php
#[ORM\Column]
#[Groups(['advert:read'])]
private string $title;

#[ORM\ManyToOne]
private ?User $user = null;  // no Group, so never exposed
```

For complex cases (computed S3 URLs, data spanning several entities), use a **Formatter** in `Service/` (see symfony-guidelines.md).

---
## 2. Writing: React → Symfony

### Symfony: `#[MapRequestPayload]` on the entity

> Detailed conventions for DTOs, `#[MapRequestPayload]`, `#[MapUploadedFile]` and `ObjectMapper`: see `symfony-guidelines.md` section 4.

When the payload maps 1:1 to the entity, use the entity directly. `#[Groups]` are only needed if the entity has fields you don't want exposed (relations, internal flags).

```php
class SearchFarmNotification
{
    #[ORM\Id]
    #[ORM\GeneratedValue(strategy: 'IDENTITY')]
    #[ORM\Column]
    private ?int $id = null;  // private with no Group, so the Serializer ignores it

    #[Assert\NotBlank]
    #[Assert\Count(min: 1)]
    public array $canals = [];

    public bool $hasNoLocation = false;

    public array $departements = [];

    #[Assert\PositiveOrZero]
    public ?int $priceMin = null;
}
```

```php
#[IsGranted('ROLE_USER')]
#[Route('/api/search-farm/alert', methods: ['POST'], format: 'json')]
public function create(#[MapRequestPayload] SearchFarmNotification $notification): Response
{
    $notification->setUser($this->getUser());
    $this->entityManager->persist($notification);
    $this->entityManager->flush();
    return new Response(null, Response::HTTP_NO_CONTENT);
}
```

`format: 'json'` is **mandatory**: without it, 422 errors come back as HTML.

`#[IsGranted('ROLE_USER')]` is **mandatory** on `/api/` routes: no protection through URL-pattern `access_control`.

### Update (PUT)

```php
#[IsGranted('ROLE_USER')]
#[Route('/api/search-farm/alert', methods: ['PUT'], format: 'json')]
public function update(#[MapRequestPayload] SearchFarmNotification $updated): Response
{
    $existing = $this->getUser()->getSearchFarmNotification();
    $existing->setCanals($updated->canals);
    $existing->setDepartements($updated->departements);
    $existing->setPriceMin($updated->priceMin);
    // ...
    $this->entityManager->flush();
    return new Response(null, Response::HTTP_NO_CONTENT);
}
```

On the React side, same pattern as POST, only the method changes:

```tsx
const mutation = useMutation({
  mutationFn: async (values: FormValues) => {
    const result = await putAlert({ body: values });
    const errors = handleSdkError(result);
    if (errors) {
      const first = FIELD_ORDER.find((name) => name in errors); // the fields in screen order, see §4
      Object.entries(errors).forEach(([field, msg]) =>
        form.setError(field as any, { message: msg }, { shouldFocus: field === first }),
      );
      throw new Error("Validation failed");
    }
  },
  onSuccess: () => queryClient.invalidateQueries({ ...getAlertsOptions() }),
});
```

> **Note**: `field as any` works around a React Hook Form typing limitation, `Object.entries()` returns `string[]` instead of the field union type. It is the only `as any` accepted in the pattern.

### Heavy update (partial update, many fields)

> The allowlist DTO + `ObjectMapper` pattern is detailed in `symfony-guidelines.md` section 4.

When the payload updates many fields on an existing entity (a User profile with 14 fields, say), `#[MapRequestPayload]` is not enough because it builds a **new instance**.

The DTO acts as an **allowlist of accepted fields**: without it, a direct mapping would let someone send `{ "roles": ["ROLE_ADMIN"] }`. The ObjectMapper only maps the DTO properties that are **initialized** (fields absent from the JSON stay uninitialized, so they are ignored).

```php
#[IsGranted('ROLE_USER')]
#[Route('/api/profile/save', methods: ['POST'], format: 'json')]
public function save(
    #[MapRequestPayload] SaveProfilePayload $payload,
    ObjectMapperInterface $objectMapper,
    EntityManagerInterface $entityManager,
    ValidatorInterface $validator,
): Response {
    $currentUser = $this->getUser();

    $objectMapper->map($payload, $currentUser);

    $errors = $validator->validate($currentUser);
    if (count($errors) > 0) {
        return $this->json($errors, 422);
    }

    $entityManager->flush();
    return new Response(null, Response::HTTP_NO_CONTENT);
}
```

> **Which one when?**
> - Few fields / dedicated entity → `#[MapRequestPayload]` on the entity + manual copy (see PUT above)
> - Many fields / existing entity → allowlist DTO + `ObjectMapper`
> - Payload ≠ entity (computed fields, aggregates, no matching entity) → DTO in `src/Dto/<Context>/` (symfony-guidelines §2, « Where a DTO and a helper live »)

### File uploads: `UploadedFile` in the DTO (SF 8.1)
> Backend upload conventions are detailed in `symfony-guidelines.md` section 4.

Backend: a flat `#[MapRequestPayload]` DTO holding `?UploadedFile` plus the text fields, identifiers in the route (rules in `symfony-guidelines.md` §4). `#[MapUploadedFile]` remains the fallback for a lone file:

```php
#[IsGranted('ROLE_USER')]
#[Route('/api/parcours/upload-image/{fieldId}', methods: ['POST'], format: 'json')]
public function uploadProjectImage(
    string $fieldId,
    #[MapUploadedFile(name: 'image', constraints: [new Assert\NotNull(), new Assert\Image(mimeTypes: ['image/jpeg', 'image/png', 'image/webp'])])]
    UploadedFile $file,
): Response {
    // ...
}
```

On the React side the SDK handles multipart uploads through `formDataBodySerializer`. Use it like any other call:

```tsx
const mutation = useMutation({
  mutationFn: async (file: File) => {
    const result = await postAvatarUpload({ body: { avatar: file } });
    const errors = handleSdkError(result);
    if (errors) throw new UserFacingError(Object.values(errors)[0]);
    return result.data;
  },
  onSuccess: () => toast.success("Avatar mis à jour"),
  onError: (error: Error) => toast.error(sdkErrorMessage(error)),
});
```

#### ⚠️ Convention: guard the file size client-side

Always check `file.size` **before** the network call and show an explicit toast. Reason: PHP silently drops uploads over `upload_max_filesize` / `post_max_size` (SAPI) **before** Symfony ever runs the `Assert\File(maxSize: …)` constraint. When that happens, `RequestPayloadValueResolver` sees a `null` payload and throws `HttpException(422)` **with an empty message**, the frontend gets a 422 with no `violations`, and the toast stays mute. We hit this in production with iPhones uploading photos over 5 MB.

Standard pattern, frontend limit mirroring the backend one:

```tsx
const AVATAR_MAX_SIZE_MB = 5; // keep in sync with Assert\File(maxSize) backend

setInput={(file) => {
  const f = file as File | null;
  if (!f) return;
  if (f.size > AVATAR_MAX_SIZE_MB * 1024 * 1024) {
    toast.error(
      `Photo trop grosse (${(f.size / 1024 / 1024).toFixed(1)} Mo). Maximum ${AVATAR_MAX_SIZE_MB} Mo.`
    );
    return;
  }
  uploadMutation.mutate(f);
}}
```

The backend keeps its `Assert\File(maxSize)` constraint as the last line of defence (the frontend can be bypassed on purpose). The two limits must stay aligned.

### Delete (DELETE)

```php
#[IsGranted('ROLE_USER')]
#[Route('/api/search-farm/alert', methods: ['DELETE'], format: 'json')]
public function delete(): Response
{
    $notification = $this->getUser()->getSearchFarmNotification();
    if ($notification) {
        $this->entityManager->remove($notification);
        $this->entityManager->flush();
    }
    return new Response(null, Response::HTTP_NO_CONTENT);
}
```

On the React side:

```tsx
const deleteMutation = useMutation({
  mutationFn: async () => {
    const result = await deleteAlert();
    handleSdkError(result);
  },
  onSuccess: () => queryClient.invalidateQueries({ ...getAlertsOptions() }),
});
```

### `#[Groups]` convention

Format: `entity:action`, lowercase.

| Use | Group name | Example |
|-------|-------------|---------|
| Read (serialization) | `entity:read` | `advert:read`, `farm:read` |
| Create (deserialization) | `entity:create` | `alert:create` |
| Update (deserialization) | `entity:update` | `alert:update` |

Add Groups **only when needed**: when the entity has fields to exclude (relations, internal flags). A simple entity doesn't need any.

```php
// Only when needed
#[MapRequestPayload(serializationContext: ['groups' => ['alert:create']])]
```

---

## 3. 422 errors
Symfony returns this automatically:

```json
{
  "type": "https://symfony.com/errors/validation",
  "title": "Validation Failed",
  "violations": [
    { "propertyPath": "canals", "title": "Choisis au moins un canal." }
  ]
}
```

`handleSdkError` (`lib/parseViolations.ts`) sorts the SDK result:
- **No error** → returns `null`
- **422** → returns `Record<string, string>` (per-field errors, parsed from `violations`)
- **No response** (network down, CORS, abort: hey-api leaves `response` undefined) → throws a `UserFacingError` saying, in French, that the server cannot be reached
- **Any other error (401, 403, 429, 500…)** → throws, caught by `onError`: a `UserFacingError` carrying the problem's `detail` when that `detail` is more than the status text, a plain `Error` otherwise

`UserFacingError` is the error class whose message the member may read. `onError` shows
`sdkErrorMessage(error)`, which returns that message and a generic fallback for anything
else, never a fixed text: « Une erreur est survenue » written by hand in a dozen `onError`
announced an expired session, a 429 from the limiter or a refusal the server had explained
as a breakdown.

**A `detail` reaches the member, so it is written for them, in French.** Outside debug,
Symfony's `ProblemNormalizer` fills `detail` with the HTTP status text: a `#[RateLimit]`
refusal comes back with « Too Many Requests ». The front never shows that text. A refusal
meant for the user needs its message in `detail` in production too, where Symfony only
writes the exception message in debug: a dedicated exception class, and a normalizer that
copies its message. A maintenance 503 carries its message in `detail` as well. Written in
`title` alone, it never reached the front, which reads `detail` only, and every island
showed « Une erreur est survenue » for the whole maintenance.

> **Nullable enum gotcha**: react-hook-form defaults enum selects to `""` when left empty. On the backend, `Enum::from('')` throws a `ValueError`, so a 500. Either the controller coerces `'' → null` before denormalizing (see `symfony-guidelines.md` section 4), or the frontend omits the key. Do both, to be safe.

### Choosing the form library (re-validated June 2026)

`react-hook-form` + `zod` + `@hookform/resolvers` is the confirmed stack. TanStack Form v1 is mature but its server-error mapping is still less clean than `setError`, and `useActionState` has no tooling outside Next:

- **No migration to TanStack Form.** Non-trivial cost (rewriting `handleSdkError`, porting every `setError`), marginal gain given that openapi-ts + Zod already cover end-to-end type safety. RHF stays.
- **No migration to React 19 Actions** (`useActionState`) for forms with structured server validation. Mapping `violations[].propertyPath` to per-field errors isn't native to Actions, and Actions wants to own the `pending`/`error` state that TanStack Query already owns. Awkward double ownership.
- **Yes to `useOptimistic`** for instant-UI mutations (toggle favourite, add to list, reorder). It composes cleanly with RHF + TanStack Query.
- **`useFormStatus`: no, not in this pattern.** It only reports `pending` for a `<form action={...}>` (React Actions). With RHF + `useMutation` (submit through `onSubmit`) it would stay `false` forever. Submission state comes from `mutation.isPending`, or from `useFormState({ control }).isSubmitting` for a deeply nested button.
- **RHF floor: ≥ 7.90** (official `<Activity/>` support since 7.85, indispensable if a form lives inside a `mode="hidden"` panel, and 7.90 fixes `useWatch` no longer updating watched objects after an `<Activity>` subtree reconnects); 7.86 adds the type-safe `getErrors` method. v8 (the compiler-first rewrite) is still in beta (`8.0.0-beta.5`, October 2026): don't adopt it before stable.

```tsx
// useOptimistic: instant UI while a TanStack Query mutation is in flight
const [favorites, setFavorites] = useState(initialFavorites);
const [optimisticFavs, addOptimisticFav] = useOptimistic(
  favorites,
  (state, newId: number) => [...state, newId],
);

const mutation = useMutation({
  mutationFn: async (id: number) => {
    const errors = handleSdkError(await postFavorite({ body: { id } }));
    if (errors) throw new UserFacingError(Object.values(errors)[0]);
  },
  onError: (error) => toast.error(sdkErrorMessage(error)),
});

const { mutateAsync } = mutation;
const addFavorite = (id: number) => {
  startTransition(async () => {
    addOptimisticFav(id);
    try {
      await mutateAsync(id);
      // After an await, an update belongs to the transition only when wrapped again.
      startTransition(() => setFavorites((current) => [...current, id]));
    } catch {
      // onError has shown the refusal; the transition ends and the value goes back.
    }
  });
};
```

The optimistic value lives as long as the transition: set outside one, React warns and it
goes back at once. `mutate` returns immediately, so the transition awaits `mutateAsync`.

The mutation is the one in §4's `FarmAlertForm`: per-field `setError` on a 422, `setError("root")` with `sdkErrorMessage(error)` otherwise. Render the root error through `useFormState`, not by reading the `form.formState` proxy at render time (React Compiler rule, see section 7):

```tsx
const { errors } = useFormState({ control: form.control });

{errors.root && (
  <p className="text-sm text-destructive">{errors.root.message}</p>
)}
```

---

## 4. React form
### Multi-field form: RHF + Zod + shadcn `Field`

For a form with several fields and client-side validation: **RHF `Controller` + shadcn `Field` family + generated Zod + `useMutation`**.

Use shadcn's agnostic **`Field`** components (`npx shadcn@latest add field`), not the RHF-coupled `<Form>/<FormField>/<FormMessage>` wrapper. Canonical shape:

```tsx
import { useForm, Controller } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { useMutation } from "@tanstack/react-query";
import { z } from "zod";
import { zSearchFarmNotification } from "@/lib/api/zod.gen"; // generated (see section 5)
import { postAlert } from "@/lib/api";
import { handleSdkError, sdkErrorMessage } from "@/lib/parseViolations";
import { Field, FieldLabel, FieldDescription, FieldError } from "@/components/ui/field";

type FormValues = z.infer<typeof zSearchFarmNotification>;

// The fields in the order the screen shows them: the first one in error takes the focus
const FIELD_ORDER = ["canals", "departements", "priceMin"] as const;

export function FarmAlertForm() {
  const form = useForm<FormValues>({
    resolver: zodResolver(zSearchFarmNotification),
    defaultValues: { canals: [], hasNoLocation: false },
  });

  const mutation = useMutation({
    mutationFn: async (values: FormValues) => {
      const result = await postAlert({ body: values });
      const errors = handleSdkError(result);
      if (errors) {
        const first = FIELD_ORDER.find((name) => name in errors);
        Object.entries(errors).forEach(([field, msg]) =>
          form.setError(field as any, { message: msg }, { shouldFocus: field === first }),
        );
        throw new Error("Validation failed");
      }
    },
    onError: (error: Error) => {
      if (error.message !== "Validation failed") {
        form.setError("root", { message: sdkErrorMessage(error) });
      }
    },
  });

  return (
    <form onSubmit={form.handleSubmit((v) => mutation.mutate(v))} className="space-y-6">
      <Controller
        name="canals"
        control={form.control}
        render={({ field, fieldState }) => (
          <Field data-invalid={fieldState.invalid}>
            <FieldLabel htmlFor={field.name}>
              Canaux <span aria-hidden="true">*</span>
            </FieldLabel>
            {/* shadcn component, with ref={field.ref}, id={field.name}, aria-required,
                aria-invalid={fieldState.invalid} and aria-describedby="canals-error" */}
            {fieldState.invalid && <FieldError id="canals-error" errors={[fieldState.error]} />}
          </Field>
        )}
      />
      <Button type="submit" disabled={mutation.isPending} focusableWhenDisabled>
        Enregistrer
      </Button>
    </form>
  );
}
```

The two keys: `data-invalid` on `<Field>` (flips the whole block into its error state) and `aria-invalid` on the control. The older `<Form>/<FormField>/<FormMessage>` pattern is tolerated in existing code but not for new code; migrate opportunistically when you touch the file.

A button disabled by its own pending state takes `focusableWhenDisabled`: the `disabled` attribute drops the focus onto the page the moment the button is clicked, while Base UI's `aria-disabled` keeps it there and still refuses a second click or submit. When `disabled` mixes in another reason, pass `focusableWhenDisabled={isPending}`; a native `<button>` takes `aria-disabled` and an early return in its handler. Keep the pointer on such a button (`data-disabled:not-aria-disabled:pointer-events-none` in `button.tsx`): without it, the second click of a double click lands on the parent and takes the focus away.

**Flow**: Zod validates on the client → SDK → Symfony validates on the server → the 422 is rendered per field through `form.setError` + `<FieldError>`.

### Leading the user to the error

RHF can only move the focus to a field it holds a focusable `ref` for, and a screen reader
only reads an error linked to the control. One audit found 11 `Controller`s out of 67
that no failed submit could reach, and five multi-step flows where a 422 on another step
left the focus on the step heading or on `<body>`.

- **Every `Controller` passes `ref={field.ref}`** to the element that takes the focus. A
  hand-made group (pills, cards, a row of buttons) is not focusable itself: give it a
  handle, `useImperativeHandle(ref, () => ({ focus: () => (chosen ?? first)?.focus() }))`,
  and pass it `field.ref`. RHF calls nothing but `focus()` on what it receives.
- **Every validated field goes through a `Controller` or `register`.** A value kept by
  `setValue` alone is not among RHF's fields: neither `handleSubmit`, nor `trigger`, nor
  `setError` can lead to it.
- **`setError` and `trigger` called by hand pass `{ shouldFocus: true }`.** Only
  `handleSubmit` focuses the first invalid field by default; without the option, the
  focus stays on the button that was clicked.
- **Field lists follow the screen order.** `trigger(names, { shouldFocus: true })`
  focuses the first invalid field in the order of the array it receives: a step listing
  `lastName` before `firstName` lands on the second field of the screen. On a 422, the
  field to focus is chosen by the screen order too, not by the order of the violations.
- **In a multi-step flow, change the step first, focus second.** `setError` focuses at
  once, so on a field of another step it reaches an unmounted element and does nothing.
  Set the errors without focus, switch to the step holding the first one, then call
  `setFocus` on that field once the step has rendered (an effect that runs on the step
  change). Any other
  step change sends the focus to the new step's heading (`tabIndex={-1}`): the button
  that held it has just unmounted, and the focus would fall on `<body>`.
- **The error is linked to the element that takes the focus**: `aria-describedby`
  pointing to the `FieldError`'s `id`, and `aria-invalid`, on the input, on the
  `SelectTrigger` rather than the `Select` root. The `role="group"` container of a
  hand-made group, or a `fieldset`, takes `aria-describedby` alone: WAI-ARIA 1.2, the W3C
  Recommendation in force, lists `aria-invalid` on the controls (`checkbox`, `combobox`,
  `textbox`, `switch` by inheritance…) and on `radiogroup`, and marks it « deprecated on
  this role in ARIA 1.2 » on `group` (§6.7 `aria-invalid`, « Used in Roles »; unchanged in
  the editor's draft of 12 October 2026). A control inside the group that accepts it, a
  checkbox or a switch, carries it; a row of `aria-pressed` buttons has none, and the
  description carries the error alone. A
  `Field` that passes its error id through context only reaches the controls that read
  that context: not a `FieldSet`, not a raw `SelectTrigger`, not a hand-made group. An
  explicit `id` on a `FieldError` overrides the context, so the control must point to
  that one.
- **A required field shows the asterisk and carries `aria-required`; an optional field
  carries neither.** Required means what the DTO or the schema requires (`NotBlank`,
  `Count(min: 1)`) for this form: an edit form whose payload requires nothing marks
  nothing. The same audit found both: ten required fields without the mark, and an edit
  form marking seven optional ones.

### Simple action / inline edit: `useMutation` + SDK + toast

For a single action (date picker, toggle, one field), RHF is overkill. `useMutation` + SDK + `handleSdkError` + toast is enough:

```tsx
import { useMutation } from "@tanstack/react-query";
import { handleSdkError, sdkErrorMessage, UserFacingError } from "@/lib/parseViolations";
import { toast } from "sonner";
import { postFieldUpdate } from "@/lib/api";

const mutation = useMutation({
  mutationFn: async (data: { id: string; value: string }) => {
    const result = await postFieldUpdate({ body: data });
    const errors = handleSdkError(result);
    if (errors) throw new UserFacingError(Object.values(errors)[0]);
  },
  onSuccess: () => toast.success("Enregistré"),
  onError: (error: Error) => toast.error(sdkErrorMessage(error)),
});
```

> **Which one when?**
> - Multi-field form with client validation → RHF + Zod + shadcn `Field`
> - Simple action, inline edit, toggle → `useMutation` + SDK + `handleSdkError` + toast

### Invalidating the cache after a mutation

Since TanStack Query 5.82, `mutationOptions()` is the counterpart of `queryOptions()`, and hey-api generates those too (`addPetMutation()` and friends): use them to factor out a mutation shared between components.

Floor: **`^5.102`**. That version drops the experimental APIs (render-time prefetching, the `promise` property on results, `experimental_beforeQuery`/`afterQuery`), fixes `queryOptions` type emission in the `.d.ts` (which directly benefits hey-api's generated options), and introduces `queryClient.query()`/`infiniteQuery()` in place of the older imperative methods, now deprecated.

Use the auto-generated queryOptions to invalidate with type safety:

```tsx
import { getResourceListOptions } from "@/lib/api";

const queryClient = useQueryClient();

const mutation = useMutation({
  mutationFn: async (values: FormValues) => {
    const errors = handleSdkError(await postAlert({ body: values }));
    if (errors) throw new UserFacingError(Object.values(errors)[0]);
  },
  onSuccess: () => queryClient.invalidateQueries({ ...getResourceListOptions({ query: filters }) }),
});
```

---

## 5. Type pipeline

```
PHP entity + #[Assert\...] + DTO
    ↓  NelmioApiDocBundle
OpenAPI YAML
    ↓  @hey-api/openapi-ts
TS types + Zod v4 + SDK + queryOptions + mutationOptions (generated into assets/lib/api/)
```

### Setup
**Backend**:

```bash
composer require nelmio/api-doc-bundle
```

**Frontend**: a single dev package (plugins and clients are **bundled**, no separate npm package), at an **exact version** (`-E`: pre-1.0 project, the maintainers ask for a pin); `zod` as a runtime dependency:

```bash
pnpm add -D -E @hey-api/openapi-ts
pnpm add zod
```

```typescript
// openapi-ts.config.ts
import { defineConfig } from "@hey-api/openapi-ts";

export default defineConfig({
  input: "./openapi.yaml",
  output: "assets/lib/api",
  plugins: [
    "@hey-api/typescript",
    "@hey-api/client-fetch",
    { name: "@hey-api/sdk", validator: { response: "zod" } }, // runtime response validation: perf cost, opt-in
    "zod",                   // Zod 4 by default ({ name: "zod", compatibilityVersion: 3 | "mini" } otherwise)
    "@tanstack/react-query", // name of the bundled plugin, NOT an npm package
  ],
});
```

When bumping (the exact pin forces you to), read the [Migrating page](https://heyapi.dev/openapi-ts/migrating) for every version crossed. Zod 4.4 is deliberately stricter, so re-run the Vitest suite when bumping. **Zod floor: 4.6.6**: before it, a large array posted against an array schema with no length limit exhausts the memory of whoever validates it (the advisory: `watch.md`). Use `z.codec()` (typed bidirectional transforms, e.g. ISO string ↔ `Date`) and `z.invertCodec()` for hand-written API ↔ domain conversions. Put `z.compile(schema)` (same API, parses 3 to 9 times faster) on the generated schemas you validate at runtime (SDK responses, large form objects). **Floor `^4.6`**: 4.5 runs out of memory on some recursive schemas, and 4.6 fixes it. `schema.validate(value)` is a boolean guard up to 35 times faster than `.safeParse().success` on a compiled schema: use it when only the verdict matters, not the errors.

### Generation

In `package.json`; why the dump goes through a temporary file is in `symfony-guidelines.md` §14.

```json
"types": "pnpm openapi:dump && pnpm openapi:gen",
"openapi:dump": "php -d memory_limit=512M bin/console nelmio:apidoc:dump --format=yaml > openapi.yaml.tmp && mv openapi.yaml.tmp openapi.yaml || { rm -f openapi.yaml.tmp; exit 1; }",
"openapi:gen": "openapi-ts"
```

`openapi.yaml` and `assets/lib/api/` are **committed**: the drift gate compares what was generated against what is checked in, and `git diff --exit-code` would see nothing if they were gitignored.

In CI: `pnpm types`, then `git diff --exit-code openapi.yaml assets/lib/api/`, catches the drift. On top of that, `oasdiff` classifies the `openapi.yaml` diff as breaking or non-breaking (see symfony-guidelines.md §13).

---

## 6. Infra: Vite + Symfony UX

React is mounted in Twig through **Symfony UX React** + **Symfony Reprise**. Link the JS package as `file:vendor/symfony/ux-react/assets` (the default wiring) so it follows the composer version. The npm `latest` dist-tag of `@symfony/ux-react` has pointed at 3.x since 3.6.0 (October 2026), but a registry install can still drift from the PHP bundle composer resolved, and the two must move together.

**Vite floor: 8.3.7**: below it, a dev server reachable from the network (`--host`, `server.host`, a container publishing its port) runs code an attacker sends, and older patches leak files the dev server should not serve (the advisories: `watch.md`). The production build is not exposed, but the dev server listens on every developer's machine.

### Layout

```
assets/
├── app.ts                    # Main entry point
├── react/controllers/        # React components mounted from Twig
│   └── mon_domaine/          # Organised by business domain
├── components/
│   ├── ui/                   # shadcn/ui (primitives)
│   └── mon_domaine/          # Reusable domain components
├── lib/
│   ├── api/                  # Generated by hey-api (types, zod v4, sdk, queryOptions, mutationOptions)
│   ├── parseViolations.ts    # 422 errors
│   └── queryClient.ts        # Shared QueryClient instance
```

- **`react/controllers/`** = page components mounted from Twig (entry points), and nothing else: the glob makes every file there an island. A test fails on a file no `react_component()` names, and an oxlint rule on a value an island exports next to its component (types stay allowed): imported elsewhere, it drags the island's whole graph along
- **`components/`** = reusable components (UI primitives, domain components)
- **`lib/`** = utilities, API client, helpers
- **`lib/api/`** = everything hey-api generates (types, Zod v4, SDK, queryOptions, mutationOptions)

### Mounting a component

```twig
{# The component assets/react/controllers/mon_domaine/MonComposant.tsx #}
<div {{ react_component('mon_domaine/MonComposant', { ... }) }}></div>
```

Every component mounted from Twig is an **isolated React app**, and TanStack Query
(`useQuery`, `useMutation`) needs a `QueryClientProvider` above it. **The mounting bridge
sets it, once for every island**: the vendored controller of « The proven path » (§6 Vite,
`assets/lib/reactIslands.ts`) renders each island inside `IslandProviders`
(`assets/lib/islandProviders.tsx`), imported next to the island's chunk so TanStack Query
stays out of the page entry:

```tsx
// assets/lib/islandProviders.tsx
export function IslandProviders({ children }: { children: ReactNode }) {
  return <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>;
}
```

The `queryClient` is shared globally (`assets/lib/queryClient.ts`), never recreated per
component. An island never writes its own `<QueryClientProvider>`: an oxlint rule refuses
it outside `islandProviders.tsx`. A project still on ux-react's own controller has nowhere to set it: it vendors the controller for this too.

**Why the bridge and not each island.** An island that forgot its provider, or called a
Query hook in the same component that returned it (the hook then sits **above** the
provider), crashes with `No QueryClient set, use QueryClientProvider to set one`. With no
error boundary, React unmounts the root, so the page is **blank, usually with nothing in
the console** beyond a React warning naming the component. On one project that shipped an
entire tool blank in production for four months, reported by a user, invisible in the
server logs since the crash is fully client-side. Set by the bridge, the provider cannot be
forgotten, and a second nested one (which renders a second `<Toaster />`) cannot appear.

To recover the real error behind a blank island, wrap the inner component in a temporary
class error boundary whose `componentDidCatch` logs `error.stack`, read the console, then
revert.

**An island reserves its height.** It mounts after Stimulus boots: its container is 0 px,
then its real height, and the page jumps. Put a skeleton inside the container
(`createRoot` empties it at mount) and the height on the skeleton: a `min-h` on the
container outlives the mount and leaves a gap wherever the island renders shorter. A
height class stays on the container only for a fixed-size box. The skeleton follows the
content's shape when known, otherwise one block at the most common height, and zero
height when Twig already knows the island renders nothing. An island outside the flow (a
modal, a fixed header, one that renders `null`) is exempt by a
`{# ilot-sans-hauteur: <reason> #}` comment above its container. An architecture test over
the templates holds it: no container without a skeleton or height class, no zero or
relative height (`min-h-0`, `h-full`), no height set only from a breakpoint.
### Vite

The Symfony integration is **Symfony Reprise** (`composer require symfony/reprise` + `pnpm add -D @symfony/reprise`), Webpack Encore's official heir for Vite and Rsbuild, under the Symfony backward-compatibility promise. It replaces `pentatrion/vite-bundle` and `vite-plugin-symfony`, whose whole scope it covers. A project still on pentatrion is a gap **to close**, and not urgent, pentatrion not being deprecated.

**The migration is only mechanical** (Twig prefix `vite_` → `reprise_`, swap the plugin, import `startStimulusApp` from `@symfony/reprise/stimulus`) **when the project registers its React controllers with an eager glob from a single entry.** Attempted on a real repo (31 August 2026), two ux-react limits block the rename-only path (still there in 3.6.0), verified in `vendor/symfony/ux-react/assets/dist/register_controller.js`:

- `registerReactControllerComponents` **hard-throws on a lazy glob** (`{ eager: false }`). Pentatrion's helper awaits the lazy import at mount, so each island ships as its own on-demand chunk; ux-react has no counterpart, and forcing `eager: true` pulls every controller (leaflet, maplibre…) into the main entry's graph on every page.
- Called from **several entries** (a page loading `app` plus a dedicated `leaflet_app`), it **rebuilds the registry from scratch instead of merging**: the last entry wins and the other's islands throw "does not exist" at mount. Its `normalizeGlobKeys` also strips the deepest common prefix of each registered set, so a scoped glob in a secondary entry resolves to names that no longer match the Twig `react_component()` calls.

**The proven path for such a repo** (migrated for real on 31 August 2026, full E2E suite green, lazy chunks verified in the build manifest): keep `react_component()` on the Twig side but bypass ux-react's JS controller entirely. Vendor pentatrion's MIT react helper (~60 lines: a module-level registry merged across `registerReactControllerComponents()` calls, and a Stimulus controller whose `connect()` awaits the module when the glob was lazy), disable the upstream controller in `controllers.json` (`@symfony/ux-react → react → enabled: false`), and register the vendored one under the identifier `react_component()` emits: `app.register('symfony--ux-react--react', ReactController)` after `startStimulusApp()`. Lazy per-page chunks and multi-entry pages survive unchanged. At every ux-react bump, re-read `register_controller.js`: remove the vendored file the day it accepts a lazy glob and merges its registry across calls. Everything else is the mechanical part: swap the Vite plugin, `vite_entry_*` → `reprise_entry_*`, `reprise.cache: true` in prod, and mind the Flex trap twice (installing Reprise stubs an `assets/app.js` and duplicates the entry tags in the base layout; removing pentatrion deletes files its recipe owns, `git status` right after).

**One prod-only trap survives the migration**: in the built output, the entry's own CSS chunk loads **before** the shared chunk that carries the Tailwind preflight, while the dev server follows JS import order. Any base-layer rule that relied on coming after the preflight (the classic `border-color: var(--color-border)` reset, JS-imported because `@tailwindcss/vite` strips base layers from CSS it processes) silently loses at equal specificity: every bare `border` goes `currentColor`, black. Neither dev, nor Vitest, nor an E2E run against the dev server sees it. Make such resets order-proof instead of order-dependent: `:root *` (specificity 0,1,0) beats the preflight's `*` whatever the stylesheet order, and staying in `@layer base` keeps explicit `border-*` utilities winning by layer order.

**While still on pentatrion**, one trap costs an hour every time. `pnpm build` rewrites
`public/build/.vite/entrypoints.json` in production mode, and Symfony then serves the
built bundles **even with `pnpm dev` running**: React changes stop appearing, HMR goes
quiet, and nothing errors. The same file carries both modes and the last writer wins. The
fix is to restart `pnpm dev`, which rewrites it in dev-server mode. The network tab
confirms the diagnosis: the page loads `/build/assets/Xxx-<hash>.js` from the Symfony port
instead of modules from `:5173`. Reflex: after any `pnpm build` in a dev session, restart
Vite before believing anything you see in the browser.

At least 1 entry point: `app` (the main one). Add more for heavy bundles loaded conditionally (maps, editors), or for the admin.

```ts
// vite.config.ts
import Symfony from "@symfony/reprise/vite";

export default defineConfig({
  input: { app: "./assets/app.ts", admin: "./assets/admin.ts" }, // sans input de premier niveau : build.rolldownOptions.input (rollupOptions n'en est qu'un alias déprécié sous Vite 8)
  plugins: [react(), Symfony({ stimulus: "assets/controllers.json" })],
});
```

```ts
// assets/app.ts
import { startStimulusApp } from "@symfony/reprise/stimulus";
import { registerReactControllerComponents } from "@symfony/ux-react";

registerReactControllerComponents(import.meta.glob("./react/controllers/**/*.{jsx,tsx}", { eager: true }));
startStimulusApp();
```

```twig
{{ reprise_entry_link_tags('app') }}
{{ reprise_entry_script_tags('app') }}
```

- **Nothing to pass for React**: in dev, Reprise injects Vite's HMR client and the React Fast Refresh preamble itself, which is why there is no equivalent to pentatrion's `{ dependency: 'react' }`.
- **In production, turn on `reprise.cache: true`** (`config/packages/reprise.yaml`): `entrypoints.json` is compiled to PHP at `cache:warmup` instead of being decoded on every request. Run `cache:clear` after each build.
- Other useful options: `integrity` (SRI), `copy` (files referenced by `asset()` from Twig), `builds` (several bundles), and the `RenderAssetTagEvent` to stamp a CSP nonce on every tag.
- **Commands**: `pnpm dev` (dev + HMR), `pnpm build` (production).

**Group the libraries every island loads.** Each `react_component()` is a dynamic entry,
and Rolldown emits one chunk per set of shared modules. Measured on one project: 82
requests on a page, 52 under 2 KB, each waiting 820 ms on average in the browser's queue
while the server answered in 42 ms. HTTP/2 moves that queue, it does not remove it. One
group each for Base UI, React Query and `lucide-react` brought it to 21 chunks and 241 KB
gzip, from 82 and 264 KB:

```ts
build: {
  rolldownOptions: {
    output: {
      codeSplitting: {
        groups: [
          { name: "vendor-baseui", test: /@base-ui[+/]/ },
          { name: "vendor-query", test: /@tanstack[+/](react-query|query-core)[@/]/ },
          { name: "vendor-icons", test: /lucide-react/ },
        ],
      },
    },
  },
},
```

Measure before adding or widening a group. An open `@tanstack` group also took
react-table, virtualisation and the generated SDK, 138 KB every island downloaded;
grouping `components/ui` gave 12 chunks but 389 KB, every page pulling every shadcn
component.

#### EasyAdmin

`Assets::addRepriseEntry()` is native since EasyAdmin 5.3, the exact counterpart of `addWebpackEncoreEntry()`. No layout override:

```php
public function configureAssets(): Assets
{
    return Assets::new()->addRepriseEntry('admin');
}
```

#### ⚠️ Migrating Webpack Encore → Vite: the Flex trap that deletes files

Removing `symfony/webpack-encore-bundle` deletes the files its Flex recipe owned and the `/node_modules/` + `/public/build/` lines of `.gitignore`: the procedure is in `symfony-guidelines.md` §14 (Removing a bundle). Afterwards, re-apply the lost Vite edits. Deployment stays transparent as long as the build hook runs `pnpm build`.

### When React, when Stimulus, when Turbo

One interactivity model:

- **A page is static Twig by default. Interactivity is a React island** (`react_component()`), however small: the pipeline (types, SDK, shadcn) makes an island cheaper to maintain than a Stimulus controller living outside that ecosystem.
- **Stimulus is mounting infrastructure only.** The `symfony/ux-react` bridge is itself a Stimulus controller, invisible, and untouched. **Do not write new custom Stimulus controllers**, not even a stateless one of a few lines: a behaviour that renders nothing (pushing an analytics event, say) is an island returning `null`. Existing custom controllers are legacy to fix, each rewritten as an island, and never a model to copy.
- **Special case, a field of an existing Symfony Form** (rich editor, datepicker, autocomplete on a server-rendered `<input>`/`<textarea>`): the form itself is legacy (principle 6), and the lasting fix is to move it to a React island. Until then, if the React equivalent already exists (a `Wysiwyg` component, say), **reuse it as an island** rather than writing a Stimulus controller that duplicates it: mount the React component and have it **sync into the hidden field** (`document.getElementById(targetId).value = ...` on update) so it goes out with the POST. One editor for the whole app, the Symfony field stays the submitted source.
- **Turbo Drive: disabled globally (`<body data-turbo="false">`), on purpose.** Turbo navigation remounts React islands (state lost, double mount). Do not re-enable it without an explicit decision; for navigation polish, the route is native View Transitions (cross-document CSS). `ux-turbo` stays installed for possible Turbo Streams / Mercure use, not for the drive.

  Note that `<body data-turbo="false">` only covers the templates that carry it. An admin
  layout that does not inherit it leaves Turbo intercepting clicks towards EasyAdmin,
  which swaps the `<body>` without a real document load: TomSelect never initialises and
  the EA assets load partially. The symptom reads as a cache problem, since a hard reload
  "fixes" it, which is exactly what a forced full load would do. Disable `turbo-core` in
  `assets/controllers.json` rather than sprinkling the attribute.

  On a project that deliberately keeps Turbo Drive on, one combination bites: a Twig form
  sitting low in a long page, plus `html { scroll-behavior: smooth }`. On submit Turbo
  swaps the whole `<body>` and resets the scroll, then animates back down to the anchor,
  so the user watches the page fly to the top and scroll back down. Wrapping the form
  block in a `<turbo-frame id="…" class="block">` fixes it, with three traps.
  `class="block"` is mandatory: an unknown element defaults to `display: inline` and Turbo
  injects no CSS. `data-turbo-action="advance"` must be left out, since promoting the
  frame navigation to a visit restores the very scroll reset being fixed, at the price of
  the URL no longer changing on submit. And the status code decides: Turbo keeps a 2xx
  inside the frame but renders any 4xx or 5xx full page, which matters because Symfony
  answers **422** on an invalid form, so the frame only covers the "valid form, processing
  failed" case. Give the success page the same frame id so it renders in place instead of
  as a bare page.
- **RSC / React Server Components: we don't do them, on purpose.** Symfony + Twig **is** the server layer already, and the React islands are the intentional client leaves. Bolting RSC on would impose a Node rendering server next to PHP (dual role, broken CleverCloud deployment, extra RSC vulnerability surface) for a problem PHP already solves. Re-open the question only if we dropped server-rendered HTML for a 100% JS frontend.
- **Whole pages in React, rendered on the server: Inertia.** When a page must reach search
  engines as full HTML *and* its layout comes from a React design system shared with another
  site (a shadcn registry), it is an Inertia v3 page through `nytodev/inertia-bundle`, not an
  island: `symfony/ux-react` has no server rendering, its controller only calls `createRoot`.
  Measured on one content page in December 2026, uncached: Twig 15.7 ms, Inertia 18.6 ms,
  `node` spawned per request 51.5 ms. Three settings the defaults get wrong:
  - cacheable routes take `stateless: true`, since the bundle reads the flash messages from
    the session and so turns every response `private`;
  - `ssr_throw_on_error: true`, or a stopped SSR server falls back to an empty page that the
    cache then keeps;
  - the SSR server binds `127.0.0.1`, as it listens on every interface by default.

  On Clever Cloud it runs as `CC_WORKER_COMMAND` on each PHP instance. The props are built in
  a PHP class and typed by an `interface`, as an island's are; the API's generated types and
  Zod do not change. An app behind a login, whose pages nobody searches for, stays on Twig
  and islands.

---

## 7. React conventions

### Files and imports

- **Files**: PascalCase (`SearchFarmAlert.tsx`)
- **Folders**: snake_case (`search_farm/`, `skills_assessment/`)
- **`packageManager` pinned** in `package.json` (the pnpm line: `symfony-guidelines.md` §14), with the lockfile committed. A
  `package-lock.json` appearing means someone installed with the wrong tool.
- **Imports**: always the `@/` alias, never relative `../../`
- **No barrel files**, except for variant sets (`index.ts` exporting a set)

```tsx
// Good
import { Button } from "@/components/ui/button";
import { postProfileSave } from "@/lib/api";

// Bad
import InputWithLabel from "../../ui/composites/InputWithLabel";
```

### Typing

- **No `any`**: use the generated types from `@/lib/api` for API payloads, and interfaces for props
- **Typed props** through an `interface` in the same file as the component

```tsx
// Good
interface EditProfileProps {
  firstName: string;
  lastName: string;
  types: Record<string, string>;
}

const EditProfile = ({ firstName, lastName, types }: EditProfileProps) => { ... };

// Bad
const EditProfile = ({ firstName, lastName, types }) => { ... };
const result = await postProfileSave({ body: data as any });
```

For payloads sent to the SDK, cast to the generated type (`SaveProfilePayload`) or shape the form state to match the type directly.

### Data fetching: `useQuery` and `useMutation`

**Reading**: `useQuery` + the generated queryOptions (§1), never `useEffect` + `fetch()` + `useState` (no cache, no retry, no invalidation). **Writing**: `useMutation` + SDK + `handleSdkError` (§4), invalidating the affected queries in `onSuccess`.

### CSS classes

Use shadcn's `cn()` for conditional classes, no ternaries inside strings.

```tsx
// Good
<div className={cn("rounded-md border p-4", isActive && "bg-primary text-white")} />

// Bad
<div className={`rounded-md border p-4 ${isActive ? "bg-primary text-white" : ""}`} />
```

### shadcn and Base UI

`react/react-guidelines.md` §3: the base, picking the right element, the update workflow,
the upstream traps.

### Performance: React Compiler

What the compiler changes in the code you write is in `react/react-guidelines.md` §2.
Here, how it is enabled on a Vite build.

⚠️ Since `@vitejs/plugin-react` v6 (Vite 8), `react({ babel: {...} })` no longer exists
(Oxc transforms) and is **silently ignored**. Two configurations actually run it.

**Native path** (plugin-react ≥ 6.1), the compiler's Rust port, more than ten times
faster than Babel, with `oxc-transform-react` as an optional peer (≥ 0.152 from
plugin-react 6.1.2, and below the ceiling the installed version declares, 0.165 for 6.4;
6.1.2 also renames `compiler.logDiagnostics` to
`compiler.reportDiagnostics`):

```js
plugins: [react({ compiler: true })]
```

Still marked experimental by the plugin: the target, to switch to during a maintenance
window, checking memoization holds in the Profiler.

**Babel path**, the stable one, with `babel-plugin-react-compiler`,
`@rolldown/plugin-babel` and `@babel/core`:

```js
plugins: [react(), babel({ presets: [reactCompilerPreset()] })]
```

**React Compiler × react-hook-form (v7)**: the `formState` proxy and `watch()` rely on internal mutability that the compiler memoizes wrongly (the lint's `incompatible-library` rule flags them). With the compiler on:

- ❌ `watch('field')` and reading `form.formState.X` at render; don't pass `formState` as a prop
- ✅ `useWatch({ control, name })`, `useFormState({ control })`, `useController` / `<Controller>` (explicit subscriptions); `getValues()` reserved for handlers and effects
- Transitional escape hatch: a `'use no memo'` directive on a problematic form component

---

## 8. Quality Assurance: frontend

### oxlint

```bash
pnpm lint          # oxlint
pnpm lint:fix      # oxlint --fix
```

`oxlint.config.ts` (`defineConfig` from `oxlint`), every category off and each rule listed:
- **The native ports** of `eslint:recommended`, typescript-eslint `recommended` and `eslint-plugin-react-hooks` 7, the React Compiler rules included as `react/*` (see `react/react-guidelines.md` §2). `set-state-in-effect` is an **error**: fix it as a derivation or event-scoped code rather than disabling it.
- **The typed rules**, through `oxlint-tsgolint` (`options.typeAware`): `no-floating-promises`, `no-misused-promises` (`checksVoidReturn.attributes: false`, since `form.handleSubmit` returns one into a JSX attribute), `switch-exhaustiveness-check`, `await-thenable`, `no-unnecessary-type-assertion`, `restrict-template-expressions`, `no-base-to-string`, `no-unnecessary-condition`. The last one needs `noUncheckedIndexedAccess` in `tsconfig.json`: without it an index access reads as always defined, and the rule flags the guards that protect it.
- **The project's guards**, `guards/*`, a JS plugin on the ESLint API (`jsPlugins: ['./lint/guards.js']`). oxlint loads no ESLint core rule, so the plugin carries its own copies of `no-restricted-syntax` and `no-restricted-globals`, one named copy per guard.
- `options: { reportUnusedDisableDirectives: 'error', denyWarnings: true }`. No Prettier-conflict config: the style rules stay off.

**Pinned at its exact version**: the JS plugins are alpha, outside semver, and an upgrade goes in only with the guards' own test green. No cache: measured on one project, 1 454 files in 4.7 s with the typed rules, where ESLint took 33 s cold.

Three traps:
- In `no-restricted-imports`, `*` stops at `/`, where ESLint's patterns were gitignore-style: each pattern takes its `/**` as well.
- `no-unused-vars` counts a `React` import as used in any JSX file: a guard refuses the import instead.
- `oxlint --fix` removes a type assertion that `tsc` sometimes needs to widen a type: run `tsc` after it.

### Knip

```bash
pnpm knip          # unused files, exports and dependencies
```

`knip.config.ts`, run by `bin/ci-local` and the CI. Its entries name what it cannot follow: `assets/app.ts`, which the Symfony plugin declares outside `build.rollupOptions`, and the islands and data loaded by `import.meta.glob`. An export that only a PHP parity test reads takes `@public` in its JSDoc, an intended alias `@alias`; any other unused export loses its `export`. Measured on one project: the whole front in 1.9 s.

### Prettier

```bash
pnpm format        # format
pnpm format:check  # check without writing
```

Config (`.prettierrc`) with `prettier-plugin-tailwindcss` (≥ 0.8, which requires Prettier ≥ 3.7) for automatic class sorting, turned on for `templates/` as well: it sorts classes in Twig templates, function calls included.

### TypeScript strict

```bash
pnpm type-check   # tsc --noEmit on every tsconfig of the project (symfony-guidelines §14, « Commands »)
```

**TypeScript 7 has been GA since July 2026**: the native Go port, published under the standard `typescript` npm package, `tsc` binary unchanged, checks 7 to 12 times faster, language server moved to LSP. Migrate from `^5.9` in two steps: **5.9 → 6.0** (adopt the new defaults and purge the deprecated flags, which 7.0 turns into hard errors) **→ 7.0**; 7.1 then checks distributive conditional types more strictly, so a bump can raise new « does not satisfy the constraint » errors. Caveat: TS 7.1 puts its programmatic API under `typescript/sync` and `typescript/async`, and a plain `import 'typescript'` gets only `version` (checked on 7.1.2), so a tool that imports `typescript` for the old API (hey-api, typescript-eslint where it still runs) goes through the `@typescript/typescript6` shim, which doesn't block pure React/TSX. The concrete setup, run for real: `"typescript": "npm:@typescript/typescript6@^6"` (what every `import 'typescript'` resolves, hey-api included) plus `"@typescript/native": "npm:typescript@^7"` (which owns the `tsc` binary); remove the alias once every such tool imports the new entry points. What the 6.0 step surfaces in practice: `baseUrl` is deprecated (anchor `paths` on `./`), and side-effect imports get type-checked (TS2882), so an extensionless CSS subpath import needs its own `.d.ts`.

> All of these are bundled in the global `/quality` skill, which auto-detects the project type. For the backend quality tools (PHPStan, PHP-CS-Fixer, Doctrine, Psalm), see `docs/symfony-guidelines.md` section 14.

### Pre-commit: husky + lint-staged

The universal frontend guardrail: oxlint + Prettier run automatically on staged `*.{ts,tsx}` files before every commit. `tsc --noEmit` and drift detection on `openapi.yaml` / `assets/lib/api/` run on top, at project level. The setup is shared with the backend (PHP-CS-Fixer, PHPStan, `lint:container`, `schema:validate`) in a single config. Details and timings in `docs/symfony-guidelines.md`, Quality Assurance section.

In an AI-assisted dev session, run `/quality` before calling a task done whenever code changed: the pre-commit hook is the final net, not the first resort.

---

## 9. Tests
The standard stack, the same on every Symfony + React project, with no "light" or "heavy" variant.

| Layer | Tool | Role |
|---|---|---|
| Unit / component | **Vitest 5** + `@testing-library/react` + `@testing-library/user-event` (jsdom) | Pure logic and isolated components |
| SDK / API mocking | **MSW 3** (Mock Service Worker) | Intercepts the generated SDK's network calls; the mocks are reusable in Storybook and dev |
| E2E / journeys | **Playwright** | Covers multi-page flows (funnel, payment, signature) in a real browser |
| Accessibility | **`@axe-core/playwright`** | WCAG audit inside every E2E spec |

```bash
pnpm test                # Vitest, full run
pnpm test:watch          # watch mode
pnpm test:e2e            # Playwright
pnpm test:e2e:ui         # Playwright in interactive UI mode
```

> **Vitest 5** (stable since September 2026) requires Node ≥ 22.12 and takes `vite` as a peer dependency. What bites when migrating from 4:
> - `clearMocks: true` is the default: call counts reset before every test, so a test that counted calls made by a previous one now fails.
> - An un-`await`ed async assertion (`resolves`, `rejects`) fails the test instead of passing silently.
> - `vi.mock`, `vi.unmock` and `vi.hoisted` throw when they are not at the top level of the file.
> - `test.sequential` and `describe.sequential` are gone: `concurrent: false`.
> - The config is no longer looked up in parent directories, and reports move to `.vitest/` (add it to `.gitignore`).
> - In Browser Mode only, `toHaveTextContent` becomes a strict equality (`toMatchTextContent` for partial or regex matching) and locators are exact by default. The jest-dom matcher under jsdom does not change.
>
> **Floor 5.0.5** (16 October 2026): before it, the servers behind `--ui`, Browser Mode and `api` ignored `server.fs.deny` and served `.env` (GHSA-p458-7748-mcp3); a plain `vitest run` was not exposed. `@vitest/mocker` 5.0.3 also closes a code injection through manual mock registration (GHSA-qxg6-89mg-rqv8).
>
> A project staying on 4 for now needs **≥ 4.1.12**: earlier versions let the `@vitest/mocker` redirect read arbitrary files (GHSA-82fw-gwwq-j7x9) and carry the same mock-registration injection.

### What to test, by return on investment

The order is in `react/react-guidelines.md` §5. On this stack, forms are tested with the SDK mocked through MSW (setup below), and "fragile" means a multi-step wizard or a component over 500 lines.

### Vitest setup

`vitest.config.ts` at the root, sharing the Vite config:

```ts
import {defineConfig, mergeConfig} from 'vitest/config';
import viteConfig from './vite.config';

export default mergeConfig(viteConfig, defineConfig({
    test: {
        environment: 'jsdom',
        setupFiles: ['./assets/test-setup.ts'],
        css: false,                       // no need to parse the CSS
        sequence: {shuffle: true},        // random order, the seed printed to replay a failure
    },
}));
```

`assets/test-setup.ts`:

```ts
import '@testing-library/jest-dom/vitest';
import {cleanup} from '@testing-library/react';
import {afterAll, afterEach, beforeAll, beforeEach, vi} from 'vitest';
import {queryClient} from './lib/queryClient';
import {server} from './test-mocks/server';

// MSW: intercepts every SDK request during the tests
beforeAll(() => server.listen({onUnhandledFrame: 'error'}));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());

// Each test starts from what jsdom gives: the DOM, its stubs and the shared cache emptied
afterEach(() => {
    cleanup();
    document.body.innerHTML = '';
    queryClient.clear();
    vi.useRealTimers();
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
});

// Set before each test, since restoreAllMocks and unstubAllGlobals undo them after the first.
// navigator.language through a getter spy, so userAgent stays intact; window.location
// through a stub, since jsdom's reload and assign are not writable.
beforeEach(() => {
    vi.spyOn(navigator, 'language', 'get').mockReturnValue('fr-FR');
    vi.stubGlobal('location', {...window.location, reload: vi.fn(), assign: vi.fn()});
});
```

### MSW setup: mocking the generated SDK

MSW intercepts at the network level, so the hey-api functions are still called for real. The big advantage over `vi.mock('@/lib/api')`: the mocks are defined once and shared between tests, Storybook and dev.

**MSW 3** (September 2026) is ESM-only and requires Node ≥ 22.12 and TypeScript ≥ 5.9. `http`, `HttpResponse` and `setupServer` keep their names; what changes in a Vitest suite:
- `onUnhandledRequest` becomes **`onUnhandledFrame`**, with no alias: TypeScript rejects the old key, and at runtime it is ignored, so unhandled requests fall back to `'warn'`.
- In a handler, `request.headers.get('cookie')` returns `null`: read the `cookies` argument of the resolver.
- MSW no longer patches `setTimeout` under fake timers: a `delay()` response needs the timers advanced (`vi.advanceTimersByTimeAsync`).

`assets/test-mocks/server.ts`:

```ts
import {setupServer} from 'msw/node';
import {handlers} from './handlers';

export const server = setupServer(...handlers);
```

`assets/test-mocks/handlers.ts`: default handlers, overridden per test when needed:

```ts
import {http, HttpResponse} from 'msw';

export const handlers = [
    http.post('/api/tunnel/validate/shares', () =>
        HttpResponse.json({status: 'identity'}),
    ),
    http.post('/api/beneficiary', async ({request}) => {
        const body = await request.json();
        return HttpResponse.json({id: 1, ...body}, {status: 201});
    }),
];
```

Per-test override:

```tsx
import {server} from '@/test-mocks/server';
import {http, HttpResponse} from 'msw';

it('shows 422 violations', async () => {
    server.use(http.post('/api/beneficiary', () =>
        HttpResponse.json({violations: [{propertyPath: 'firstName', title: 'Required'}]}, {status: 422}),
    ));
    // … render and assert
});
```

### TanStack Query wrapper: a throwaway `QueryClient`

Every component using `useMutation` / `useQuery` has to be rendered inside a `QueryClientProvider`. Write a helper:
```tsx
import {QueryClient, QueryClientProvider} from '@tanstack/react-query';
import {render} from '@testing-library/react';

export function renderWithQueryClient(ui: ReactElement) {
    const qc = new QueryClient({
        defaultOptions: {
            mutations: {retry: false},
            queries: {retry: false, gcTime: 0},
        },
    });
    return render(<QueryClientProvider client={qc}>{ui}</QueryClientProvider>);
}
```

`retry: false` + `gcTime: 0` give you immediate errors and no cache bleeding between tests.

An island's test renders it the way the bridge mounts it: `render(ui, { wrapper: IslandProviders })`
in a `renderIsland` helper, the test setup clearing the shared `queryClient` after each test.

### Node ≥ 24.6: hand fetch Node's `File` during a multipart exchange

Under jsdom, Node's fetch wraps an uploaded file with the global `File`, jsdom's, which
cannot read it: every test that sends a `FormData` with a file fails
(`RequestContentLengthMismatchError`), and msw's `request.formData()` throws. A setup file
of its own, `assets/test-setup.node-file.ts`, imported by the jsdom setup, puts Node's
`File` (`node:buffer`) back on the global while a `Request` with a `FormData` body is built
and while a `formData()` reads, then restores jsdom's in a `finally`, with a counter for
overlapping reads. It sits outside `vi.stubGlobal`, which only acts between tests, so it is
the one exception to a guard against globals replaced by hand. It is removed once Vitest
fixes the defect upstream (`watch.md`).

### Vitest + React 19 + shadcn gotchas

**Portal-based primitives (Select, Dialog, Popover) are fragile in jsdom.** Portals, pointer events and focus traps all misbehave without a real layout engine. Two options:

1. **Mock locally**, turning the shadcn Select into a native `<select>` when the test only needs the `onValueChange` contract:
    ```tsx
    vi.mock('@/components/ui/select', () => {
        const React = require('react');
        const Ctx = React.createContext({});
        return {
            Select: ({value, onValueChange, children}: any) => (
                <Ctx.Provider value={{value, onValueChange}}>{children}</Ctx.Provider>
            ),
            SelectTrigger: () => {
                const {value, onValueChange} = React.useContext(Ctx);
                return <select role="combobox" value={value ?? ''}
                               onChange={(e) => onValueChange?.(e.target.value)} />;
            },
            SelectValue: () => null,
            SelectContent: ({children}: any) => <div style={{display: 'none'}}>{children}</div>,
            SelectItem: ({value, children}: any) => /* injects an <option> */,
        };
    });
    ```

2. **Switch to Vitest Browser Mode** (stable since Vitest 4) for the specs that genuinely interact with Select / Dialog / Popover. The provider is a separate package (`pnpm add -D @vitest/browser-playwright`) and is passed as a **function**:
    ```ts
    import {playwright} from '@vitest/browser-playwright';

    test: {
        browser: {
            enabled: true,
            provider: playwright(),
            instances: [{browser: 'chromium'}],
        },
    },
    ```
    Faster to write than a complex mock, slower to run (a real browser). Use it case by case. jsdom stays the default for light unit tests.

**Find fields by their label.** The prescribed `Field` pattern wires it (`<FieldLabel htmlFor>` + the control's `id`), so `getByLabelText(/Nom/)` resolves. A legacy form whose `<Label>` has no `htmlFor` won't: wire it in the component, and until then use this helper:

```ts
function inputByLabel(labelText: RegExp): HTMLInputElement {
    for (const label of screen.getAllByText(labelText)) {
        const input = label.closest('div')?.querySelector('input, textarea');
        if (input instanceof HTMLInputElement || input instanceof HTMLTextAreaElement) {
            return input as HTMLInputElement;
        }
    }
    throw new Error(`No input found for label ${labelText}`);
}
```

### E2E with Playwright

Full details in `symfony-guidelines.md` §13 (Playwright shares the backend's DB infrastructure: the `app:e2e:seed` command, a pre-logged `storageState`, and so on). On the React side, what to know:

1. **One spec per user journey**, not per page. The granularity is "what a user is trying to do". So `checkout.spec.ts`, not `step-amount.spec.ts` + `step-identity.spec.ts`.
2. **Semantic locators**: `page.getByRole('button', {name: /valider/i})` rather than `page.locator('.btn-submit')`. It survives Tailwind refactors.
3. **shadcn forms**: `await page.getByLabel(/Nom/i).fill('Dupont')`. If the `Label` isn't wired, fall back to `getByPlaceholder` or `getByRole('textbox', {name: ...})`.
4. **Inline a11y in every spec**: the `AxeBuilder` check shown in `symfony-guidelines.md` §13, plus structure with `await expect(page).toMatchAriaSnapshot()` (full-page aria snapshots since Playwright 1.61). Playwright 1.66 adds `[required]` to the snapshot of a required control: update the form snapshots in the same commit as the bump.

### What is NOT worth testing on the frontend

The list is in `react/react-guidelines.md` §5; the SDK-and-display case is covered by the functional PHPUnit contract test. Assert with `toHaveTextContent` + `toBeVisible` rather than a snapshot, and add a test because the component's complexity justifies it, not by reflex.

---

## 10. Forbidden anti-patterns

Hard rules on the frontend. If you find them in existing code, that code is to refactor, not to copy.

**Data fetching / mutations**
- `useEffect(() => { fetch('/api/...') })` + `useState`: use `useQuery` with the queryOptions hey-api generates
- A bare `fetch()`: use the generated SDK functions (`postX`, `getY`…)
- A mutation without `handleSdkError`: the 422s are silently lost for the user
- `new QueryClient()` inside a component: import the shared `queryClient`
- A `<QueryClientProvider>` written in an island: the mounting bridge sets it (`IslandProviders`, §6)

**Forms**
- `useState` for the state of a multi-field form with validation: use RHF + Zod
- The shadcn `<Form>/<FormField>/<FormMessage>` for **new** code: legacy pattern, use `Controller` + the `Field` family (`data-invalid`, `<FieldError>`)
- A hand-written Zod schema for an API payload: import it from `zod.gen`
- A bespoke 422 catch: use `handleSdkError` + a per-field `form.setError`
- A fixed text in `onError` (« Une erreur est survenue »), or `error.message` shown as is: show `sdkErrorMessage(error)` (§3)
- A `Controller` without `ref={field.ref}`, a validated field held by `setValue` alone, a `setError` or `trigger` without `shouldFocus`: the failed submit cannot lead to the field (§4)
- An auth form (login, registration, password) in React: keep it in Twig + Symfony Form
- Any other form in Twig, a Symfony Form type or hand-written HTML, simple or not: make it a React island (principle 6). Only the forms Symfony or a bundle builds itself (EasyAdmin's CRUD) stay as they are
- A React form that manipulates the entity directly instead of a derived payload: go through a backend DTO when the form edits a subset of fields

**Upload**
- A file upload with no `file.size` guard on the frontend: PHP's SAPI drops silently past `upload_max_filesize`, the resolver (`#[MapRequestPayload]` DTO or `MapUploadedFile`) returns an empty 422 and the toast stays mute. Frontend limit mirrors the backend one (`Assert\File(maxSize)`)
- A hand-rolled `FormData` upload: the SDK handles multipart through `formDataBodySerializer`

**Typing**
- `any`, with one tolerated exception: `form.setError(field as any, ...)` (the documented RHF workaround for `Object.entries()` typing)
- Props typed inline without an `interface`: declare an `interface Props` in the same file
- `as any` on a payload sent to the SDK: shape the form state to match the generated type, or cast to it

**React 19 / React Compiler**
- `useMemo` / `useCallback` / `React.memo` without concrete profiling: the React Compiler places them, adding them by hand is noise (and they become no-ops)
- `forwardRef`: React 19 takes `ref` as a plain prop
- `useEffect` to derive state from other state: compute during render
- `watch()` or reading the `formState` proxy at render with the compiler on: use `useWatch` / `useFormState({ control })` / `useController` (the `incompatible-library` lint rule)

**Styling / UI kit**
- A raw `<button>` for an **action** or a **link**: `<Button>` for the action, `<ButtonLink>` for the link. _NB: a raw `<button>` stays correct for bespoke cases (tile, clickable card, absolute micro-icon, dropzone), and toggles go to `Toggle`/`ToggleGroup`, see `react/react-guidelines.md` §3._
- `className={...ternary...}` inside a template literal: use shadcn's `cn()` for conditional classes
- `alert()` or `window.confirm()`: use sonner's `toast` and shadcn's `Dialog` / `AlertDialog`
- A `lucide-react` icon hand-mounted and animated as a loading indicator: use shadcn's `Spinner` (`react/react-guidelines.md` §3)

**Imports / structure**
- Relative imports `../../components/...`: use the `@/` alias
- A barrel `index.ts` re-exporting N unrelated components: only for coherent variant sets

**Twig integration**
- A new custom Stimulus controller (state, fetch, logic): that is a React island; Stimulus is only the UX mounting bridge (see section 6)
- Re-enabling Turbo Drive without an explicit decision: it remounts React islands (state lost); the site is deliberately on `data-turbo="false"`

---

## 11. Summary

| What | How |
|------|---------|
| Data at mount | Twig props (`react_component`) + Serializer `#[Groups]` |
| Dynamic data | `useQuery` + auto-generated queryOptions (hey-api + TanStack Query) |
| API → React serialization | Serializer + `#[Groups]` (simple) or a Formatter (complex) |
| Multi-field form | RHF `Controller` + shadcn `Field` + generated Zod + `useMutation` |
| Simple action / inline edit | `useMutation` + SDK + `handleSdkError` + toast |
| Create (POST) | `#[MapRequestPayload]` on the entity, `format: 'json'`, `#[IsGranted]` |
| Update (PUT, few fields) | `#[MapRequestPayload]`, same pattern as POST |
| Update (POST, many fields) | Allowlist DTO + `ObjectMapper` |
| File upload | Flat `#[MapRequestPayload]` DTO + `UploadedFile` + Assert (SF 8.1) + SDK (multipart handled) |
| Delete (DELETE) | `useMutation` + `DELETE` + `invalidateQueries` |
| Filtered read (GET) | `#[MapQueryString]` on a filter DTO |
| 422 errors | `handleSdkError` + per-field `form.setError()` |
| 403/404/500 errors | `form.setError("root", { message: sdkErrorMessage(error) })` |
| Group naming | `entity:read`, `entity:create`, `entity:update` |
| TS types + Zod v4 + SDK + queryOptions/mutationOptions | Generated by `pnpm types` → `assets/lib/api/` |
| Any form but auth and bundle-built ones (EasyAdmin CRUD) | React island (RHF + shadcn `Field` + generated Zod + SDK), even on a Twig page |
| Auth / security | Twig + Symfony Form (not React) |
| API route security | `#[IsGranted('ROLE_USER')]` on the method or class |
| Frontend infra | Vite + Symfony Reprise + Symfony UX React |
| Mounting a component | `react_component()` in Twig |
| Package manager | pnpm |
