<?php

declare(strict_types=1);

namespace App\Entity;

use App\Dto\SaveProfilePayload;
use Symfony\Component\ObjectMapper\Attribute\Map;

#[Map(source: SaveProfilePayload::class)]
class User
{
    private ?string $phone = null;

    public function __construct(private readonly string $email)
    {
    }
}
