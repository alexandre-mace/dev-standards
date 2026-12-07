<?php

declare(strict_types=1);

namespace App\Command;

use Symfony\Component\Console\Attribute\AsCommand;
use Symfony\Component\Console\Command\Command;
use Symfony\Component\Console\Input\InputInterface;
use Symfony\Component\Console\Style\SymfonyStyle;
use Symfony\Component\Scheduler\Attribute\AsCronTask;

#[AsCronTask('0 1 * * *', timezone: 'Europe/Paris', arguments: '--no-interaction')]
#[AsCommand(name: 'app:export-data-to-anon-database')]
class ExportDataToAnonDatabaseCommand
{
    public function __invoke(SymfonyStyle $io, InputInterface $input): int
    {
        // Le garde ne protège pas : l'entrée d'un RunCommandMessage reste interactive.
        $continue = $input->isInteractive()
            ? $io->confirm('Voulez-vous continuer ?', false)
            : true;

        if (!$continue) {
            $io->info('Export annulé.');

            return Command::FAILURE;
        }

        return Command::SUCCESS;
    }
}
