<?php

declare(strict_types=1);

namespace App\Entity;

use Symfony\Component\Security\Core\User\EquatableInterface;
use Symfony\Component\Security\Core\User\UserInterface;

class User implements EquatableInterface
{
    public function isEqualTo(UserInterface $user): bool
    {
        return true;
    }
}
