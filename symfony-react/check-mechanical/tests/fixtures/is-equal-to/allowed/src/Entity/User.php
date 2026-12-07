<?php

declare(strict_types=1);

namespace App\Entity;

class User
{
    // isEqualTo() n'est plus écrit : user_checker_on_refresh s'en charge.
    public function isActive(): bool
    {
        return true;
    }
}
