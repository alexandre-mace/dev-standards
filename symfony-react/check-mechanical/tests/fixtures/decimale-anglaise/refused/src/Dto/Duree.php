<?php

use Symfony\Component\Validator\Constraints as Assert;

final class Duree
{
    #[Assert\Range(notInRangeMessage: 'La durée doit être comprise entre {{ min }} et {{ max }} heures.', min: 0.25, max: 24)]
    public $heures;
}
