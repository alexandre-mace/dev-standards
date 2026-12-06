<?php

declare(strict_types=1);

namespace App\Api;

final class HubspotApi
{
    private const MAX_ATTEMPTS = 3;

    public function fetch(): array
    {
        $attempt = 0;
        while ($attempt < self::MAX_ATTEMPTS) {
            ++$attempt;
            $response = $this->client->request('GET', '/contacts');
        }
        for ($retries = 0; $retries < 3; ++$retries) {
            $response = $this->client->request('GET', '/deals');
        }
        do {
            $response = $this->client->request('GET', '/owners');
        } while (--$maxTries > 0);

        return [];
    }
}
