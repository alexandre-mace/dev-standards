<?php

declare(strict_types=1);

namespace App\Entity;

use Doctrine\DBAL\Types\Types;
use Doctrine\ORM\Mapping as ORM;

#[ORM\Entity]
class Parcelle
{
    #[ORM\Column(type: Types::SMALLINT)]
    private int $rang = 0;

    #[ORM\Column(type: 'integer')]
    private string $code = '';

    #[ORM\Column(type: 'boolean')]
    private int $drapeau = 0;

    #[ORM\Column(options: ['default' => false])]
    private bool $bio = false;
}
