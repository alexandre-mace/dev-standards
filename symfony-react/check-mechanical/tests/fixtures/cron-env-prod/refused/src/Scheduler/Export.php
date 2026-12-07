<?php

declare(strict_types=1);

namespace App\Scheduler;

use Symfony\Component\Scheduler\Attribute\AsCronTask;
use Symfony\Component\Scheduler\Attribute\AsPeriodicTask;

#[AsCronTask('0 1 * * *', env: 'prod', arguments: '--no-interaction')]
final class Export
{
}

#[AsPeriodicTask(frequency: '1 hour', env: "prod")]
final class Refresh
{
}
