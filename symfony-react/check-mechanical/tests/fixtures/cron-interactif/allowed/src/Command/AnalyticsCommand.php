<?php

declare(strict_types=1);

namespace App\Command;

use Symfony\Component\Console\Attribute\AsCommand;
use Symfony\Component\Console\Command\Command;
use Symfony\Component\Console\Style\SymfonyStyle;
use Symfony\Component\Scheduler\Attribute\AsCronTask;

// Aucune question : pas besoin de --no-interaction ($io->confirm() n'est pas appelé).
#[AsCronTask('0 3 * * *', timezone: 'Europe/Paris')]
#[AsCommand(name: 'app:analytics')]
final class AnalyticsCommand
{
    public function __invoke(SymfonyStyle $io): int
    {
        $io->success('Fait.');

        return Command::SUCCESS;
    }
}
