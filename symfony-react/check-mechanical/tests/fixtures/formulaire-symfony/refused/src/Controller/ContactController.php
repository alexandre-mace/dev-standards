<?php

declare(strict_types=1);

namespace App\Controller;

final class ContactController
{
    public function __invoke(): void
    {
        $form = $this->createFormBuilder()->getForm();
    }
}
