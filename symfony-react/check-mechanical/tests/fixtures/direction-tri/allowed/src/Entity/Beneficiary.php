<?php

declare(strict_types=1);

namespace App\Entity;

use Doctrine\ORM\Mapping as ORM;

#[ORM\Entity]
class Beneficiary
{
    #[ORM\OneToMany(targetEntity: Investment::class, mappedBy: 'beneficiary')]
    #[ORM\OrderBy(['id' => \SortDirection::Ascending])]
    private Collection $investments;
}
