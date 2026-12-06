<?php

declare(strict_types=1);

namespace App\Dto;

use App\Entity\User;
use Symfony\Component\ObjectMapper\Attribute\Map;

// Pas de constructeur, pas de = null, pas de readonly.
#[Map(target: User::class)]
final class SaveProfilePayload
{
    public ?string $firstName;
    public ?string $lastName;

    #[Map(if: false)]
    public ?string $debugOnly;
}
