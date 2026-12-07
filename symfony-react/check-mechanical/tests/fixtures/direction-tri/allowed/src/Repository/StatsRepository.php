<?php

declare(strict_types=1);

namespace App\Repository;

final class StatsRepository
{
    public function top(): array
    {
        // Le QueryBuilder de DBAL ne prend qu'une chaîne.
        return $this->getEntityManager()->getConnection()->createQueryBuilder()
            ->select('f.id')->from('farm', 'f')
            ->orderBy('f.id', 'DESC')
            ->fetchAllAssociative();
    }
}
