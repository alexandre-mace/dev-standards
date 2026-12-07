<?php

declare(strict_types=1);

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

final class Upload
{
    public function __construct(
        #[Assert\File(extensions: ['pdf' => 'application/pdf'])]
        public mixed $document = null,
        #[Assert\Image(mimeTypes: ['image/jpeg', 'image/png'])]
        public mixed $photo = null,
    ) {
    }
}
