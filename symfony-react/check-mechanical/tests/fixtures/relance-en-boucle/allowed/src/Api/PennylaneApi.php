<?php

declare(strict_types=1);

namespace App\Api;

final class PennylaneApi
{
    public function all(): array
    {
        $entries = [];
        $cursor = null;
        // while ($attempt < 3) serait une relance à la main
        do {
            $page = $this->client->request('GET', '/invoices', ['query' => ['cursor' => $cursor]])->toArray();
            $entries = [...$entries, ...$page['items']];
            $cursor = $page['next_cursor'];
        } while (null !== $cursor && \count($entries) < 1000);
        foreach ($entries as $retry) {
        }

        return $entries;
    }
}
