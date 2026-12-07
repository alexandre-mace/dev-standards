<?php

declare(strict_types=1);

namespace App\Scheduler;

use Symfony\Component\Scheduler\Attribute\AsCronTask;

// Gardée par CC_ENV, et non par env: 'prod'.
#[AsCronTask('0 1 * * *', arguments: '--no-interaction')]
final class Export
{
}

#[AsCronTask('0 2 * * *', env: 'dev')]
final class DevOnly
{
}
