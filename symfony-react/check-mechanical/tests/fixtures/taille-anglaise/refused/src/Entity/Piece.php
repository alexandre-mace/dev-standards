<?php

use Symfony\Component\Validator\Constraints as Assert;

final class Piece
{
    #[Assert\File(maxSize: self::MAX, maxSizeMessage: 'Le fichier ne peut pas dépasser {{ limit }} {{ suffix }}.')]
    public $fichier;
}
