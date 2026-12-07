<?php

declare(strict_types=1);

namespace App\Command;

use Symfony\Component\Console\Attribute\AsCommand;
use Symfony\Component\Console\Command\Command;
use Symfony\Component\Console\Style\SymfonyStyle;

// Une commande qui pose une question mais n'est pas planifiée.
#[AsCommand(name: 'app:import')]
final class ImportCommand
{
    public function __invoke(SymfonyStyle $io): int
    {
        if (!$io->confirm('Importer ?', false)) {
            return Command::FAILURE;
        }

        return Command::SUCCESS;
    }
}
