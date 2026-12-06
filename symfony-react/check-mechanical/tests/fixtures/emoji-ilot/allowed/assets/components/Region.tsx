export function Region() {
  return (
    <p>
      {/* 📍 l'icône reste décorative */}
      <span aria-hidden="true">📍</span> Région
      <span aria-hidden>🌾</span> Cultures
      <span aria-hidden={true}>🐄</span> Élevage
      <span role="img" aria-label="Attention">⚠️</span>
      <span aria-label="Terminé" role="img">✅</span>
    </p>
  );
}
// 🚜 un commentaire
/* 🌱 un bloc */
