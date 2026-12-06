<?php

declare(strict_types=1);

namespace App\Dto;

use App\Entity\User;
use Symfony\Component\ObjectMapper\Attribute\Map;

#[Map(User::class)]
#[\AllowDynamicProperties]
final readonly class ReadonlyPayload
{
    public ?string $phone;
}
