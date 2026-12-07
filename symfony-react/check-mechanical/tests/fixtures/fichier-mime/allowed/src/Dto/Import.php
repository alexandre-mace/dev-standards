<?php

declare(strict_types=1);

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

final class Import
{
    public function __construct(
        #[Assert\File(
            extensions: ['csv' => ['text/csv', 'text/plain']],
            extensionsMessage: 'Déposez un fichier CSV.',
            mimeTypesMessage: 'Déposez un fichier CSV.',
        )]
        public mixed $file = null,
    ) {
    }
}
