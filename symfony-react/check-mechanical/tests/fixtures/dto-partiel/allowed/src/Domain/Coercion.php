<?php

declare(strict_types=1);

namespace App\Domain;

/**
 * Exclu du mapping par #[Map(if: false)].
 */
final readonly class Coercion
{
    public function __construct(public ?string $value = null)
    {
    }
}
