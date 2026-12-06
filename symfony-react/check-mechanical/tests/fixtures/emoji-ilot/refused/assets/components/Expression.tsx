export function Expression({ ok }: { ok: boolean }) {
  return <p>{ok ? "✅" : "❌"} Statut</p>;
}
