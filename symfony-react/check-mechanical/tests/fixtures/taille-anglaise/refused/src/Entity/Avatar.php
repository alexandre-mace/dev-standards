<?php

use Symfony\Component\Validator\Constraints as Assert;

final class Avatar
{
    #[Assert\Image(maxSize: '5M', mimeTypes: ['image/png'])]
    public $image;
}
