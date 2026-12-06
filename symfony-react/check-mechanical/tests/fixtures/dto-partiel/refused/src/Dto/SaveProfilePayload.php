<?php

declare(strict_types=1);

namespace App\Dto;

use App\Entity\User;
use Symfony\Component\ObjectMapper\Attribute\Map;

#[Map(target: User::class)]
final class SaveProfilePayload
{
    public ?string $firstName = null;
    public readonly ?string $lastName;

    public function __construct()
    {
    }
}
