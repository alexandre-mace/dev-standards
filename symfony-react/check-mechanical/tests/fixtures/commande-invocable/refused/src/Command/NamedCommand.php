<?php

declare(strict_types=1);

namespace App\Command;

final class NamedCommand
{
    public static function getDefaultName(): string
    {
        return 'app:named';
    }
}
