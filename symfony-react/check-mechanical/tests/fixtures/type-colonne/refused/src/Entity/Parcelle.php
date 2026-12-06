<?php

declare(strict_types=1);

namespace App\Entity;

use Doctrine\DBAL\Types\Types;
use Doctrine\ORM\Mapping as ORM;

#[ORM\Entity]
class Parcelle
{
    #[ORM\Column(type: 'integer')]
    private int $surface = 0;

    #[ORM\Column(type: Types::BOOLEAN, options: ['default' => false])]
    private bool $bio = false;

    #[ORM\Column(type: 'boolean', nullable: true)]
    private ?bool $irriguee = null;
}
