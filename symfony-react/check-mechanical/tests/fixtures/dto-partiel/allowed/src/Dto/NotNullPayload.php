<?php

declare(strict_types=1);

namespace App\Dto;

use App\Entity\User;
use Symfony\Component\ObjectMapper\Attribute\Map;
use Symfony\Component\ObjectMapper\Condition\IsNotNull;

#[Map(target: User::class)]
final class NotNullPayload
{
    #[Map(if: new IsNotNull())]
    public ?string $phone = null;
}
