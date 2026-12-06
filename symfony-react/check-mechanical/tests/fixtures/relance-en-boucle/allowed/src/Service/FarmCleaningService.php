<?php

declare(strict_types=1);

namespace App\Service;

final class FarmCleaningService
{
    public function ping(): void
    {
        $this->client->request('GET', '/health');
    }

    private function withRetry(callable $callback, int $maxAttempts = 3): mixed
    {
        for ($i = 1; $i <= $maxAttempts; ++$i) {
            try {
                return $callback();
            } catch (\PDOException) {
            }
        }

        return null;
    }
}
