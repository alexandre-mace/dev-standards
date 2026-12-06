<?php

declare(strict_types=1);

namespace App\Service;

final class Importer
{
    public function run(): void
    {
        for ($attempt = 0; $attempt < 3; ++$attempt) {
            $this->import();
        }
    }
}
