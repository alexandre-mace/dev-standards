<?php

declare(strict_types=1);

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

final class Legacy
{
    public function __construct(
        #[Assert\File(['mimeTypes' => ['application/pdf']])]
        public mixed $file = null,
    ) {
    }
}
