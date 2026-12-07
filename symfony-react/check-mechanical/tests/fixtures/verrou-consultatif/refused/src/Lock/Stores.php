<?php

declare(strict_types=1);

namespace App\Lock;

use Symfony\Component\Lock\Store\DoctrineDbalPostgreSqlStore;
use Symfony\Component\Lock\Store\StoreFactory;

final class Stores
{
    public function advisory(object $connection): object
    {
        return StoreFactory::createStore($connection, true);
    }

    public function direct(object $connection): object
    {
        return new DoctrineDbalPostgreSqlStore($connection);
    }
}
