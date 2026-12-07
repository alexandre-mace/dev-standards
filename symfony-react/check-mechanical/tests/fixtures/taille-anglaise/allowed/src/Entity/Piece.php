<?php

use Symfony\Component\Validator\Constraints as Assert;

final class Piece
{
    public const int MAX_SIZE_BYTES = 20_000_000;

    #[Assert\File(
        maxSize: self::MAX_SIZE_BYTES,
        maxSizeMessage: 'Le fichier ne peut pas dépasser '.(self::MAX_SIZE_BYTES / 1_000_000).' Mo.',
    )]
    public $fichier;

    #[Assert\File(mimeTypes: ['application/pdf'])]
    public $pdf;
}
