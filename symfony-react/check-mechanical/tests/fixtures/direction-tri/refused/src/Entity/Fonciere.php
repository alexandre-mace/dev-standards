<?php

declare(strict_types=1);

namespace App\Entity;

use Doctrine\ORM\Mapping as ORM;

#[ORM\Entity]
class Fonciere
{
    #[ORM\OneToMany(targetEntity: Valuation::class, mappedBy: 'fonciere')]
    #[ORM\OrderBy(['startDate' => 'DESC', 'id' => \SortDirection::Descending])]
    private Collection $valuations;
}
