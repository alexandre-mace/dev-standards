<?php

declare(strict_types=1);

namespace App\Command;

use Symfony\Component\Console\Attribute\AsCommand;
use Symfony\Component\Console\Command\Command;
use Symfony\Component\Console\Style\SymfonyStyle;
use Symfony\Component\Scheduler\Attribute\AsPeriodicTask;

// Sans --no-interaction, la question lit le STDIN vide du worker.
#[AsPeriodicTask(frequency: '1 day', arguments: '--force')]
#[AsCommand(name: 'app:purge')]
final class PurgeCommand
{
    public function __invoke(SymfonyStyle $io): int
    {
        $answer = $io->choice('Quelle table ?', ['a', 'b'], 'a');

        return Command::SUCCESS;
    }
}
