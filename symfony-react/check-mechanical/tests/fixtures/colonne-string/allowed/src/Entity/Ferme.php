<?php

declare(strict_types=1);

namespace App\Entity;

use Doctrine\DBAL\Types\Types;
use Doctrine\ORM\Mapping as ORM;

#[ORM\Entity]
class Ferme
{
    #[ORM\Column(length: 255)]
    private string $nom = '';

    #[ORM\Column(type: Types::TEXT)]
    private string $description = '';

    #[ORM\Column(type: 'string', enumType: Statut::class)]
    private Statut $statut;

    // #[ORM\Column(type: 'string')] sur une chaîne est redondant
    #[ORM\Column(type: Types::STRING, length: 2)]
    private int $departement = 0;
}
