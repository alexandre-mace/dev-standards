<?php

declare(strict_types=1);

namespace App\Security;

final class LoginFormAuthenticator
{
    public function check(object $manager, string $token): bool
    {
        // Hors d'un contrôleur, aucun attribut ne s'applique.
        return $manager->isCsrfTokenValid($token);
    }
}
