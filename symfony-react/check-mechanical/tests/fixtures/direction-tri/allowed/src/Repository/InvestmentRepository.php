<?php

declare(strict_types=1);

namespace App\Repository;

use Doctrine\Common\Collections\Criteria;
use Doctrine\Common\Collections\Order;
use Doctrine\ORM\Query\Expr;

final class InvestmentRepository
{
    public function all(): array
    {
        // ->orderBy('inv.id', 'ASC') déprécié en ORM 3.8
        $qb = $this->createQueryBuilder('inv')
            ->orderBy('inv.createdAt', \SortDirection::Descending)
            ->addOrderBy('inv.id', \SortDirection::Ascending)
            ->addOrderBy('inv.label');
        $qb->orderBy(new Expr\OrderBy('inv.amount', \SortDirection::Descending));
        $criteria = Criteria::create()->orderBy(['id' => Order::Ascending]);
        $legacy = Criteria::create()->orderBy(['id' => 'ASC']);
        $this->collection->add('ASC');
        $qb->andWhere('inv.status = :asc')->setParameter('asc', 'ASC');

        return $this->findBy([], ['createdAt' => 'DESC', 'id' => 'DESC']);
    }
}
