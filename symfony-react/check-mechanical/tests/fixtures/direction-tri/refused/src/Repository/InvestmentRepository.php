<?php

declare(strict_types=1);

namespace App\Repository;

use Doctrine\ORM\Query\Expr;

final class InvestmentRepository
{
    public function all(bool $recent): array
    {
        $qb = $this->createQueryBuilder('inv')
            ->orderBy('inv.createdAt', 'DESC')
            ->addOrderBy('inv.id', 'desc');
        $qb->orderBy('CASE WHEN i.paymentDate IS NOT NULL THEN i.paymentDate ELSE i.date END', 'ASC');
        $results = $qb->addOrderBy('i.id', "ASC")->getQuery()->getResult();
        $qb->orderBy(\sprintf('%s.lastName', $alias), 'ASC');
        $qb->orderBy('inv.date', $recent ? 'DESC' : 'ASC');
        $qb->orderBy(new Expr\OrderBy('inv.amount', 'DESC'));
        $order = new Expr\OrderBy();
        $order->add('inv.id', 'ASC');

        return $results;
    }
}
