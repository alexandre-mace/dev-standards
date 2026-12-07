<?php

declare(strict_types=1);

namespace App\Lock;

use Symfony\Component\Lock\Store\StoreFactory;

final class Stores
{
    // Pas de PostgreSqlStore : la table de DoctrineDbalStore.
    public function table(object $connection): object
    {
        return StoreFactory::createStore($connection);
    }
}
