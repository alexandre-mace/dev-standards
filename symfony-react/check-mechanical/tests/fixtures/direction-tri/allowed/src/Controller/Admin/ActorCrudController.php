<?php

declare(strict_types=1);

namespace App\Controller\Admin;

final class ActorCrudController
{
    public function configureCrud(Crud $crud): Crud
    {
        return $crud->setDefaultSort(['name' => 'ASC', 'id' => 'ASC']);
    }
}
