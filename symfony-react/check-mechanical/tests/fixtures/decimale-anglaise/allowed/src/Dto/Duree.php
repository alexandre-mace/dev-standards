<?php

use Symfony\Component\Validator\Constraints as Assert;

final class Duree
{
    #[Assert\Range(notInRangeMessage: 'La durée doit être comprise entre 0,25 et 24 heures.', min: 0.25, max: 24)]
    public $heures;

    #[Assert\Range(notInRangeMessage: 'Le taux doit être entre {{ min }} et {{ max }} %.', min: 0, max: 100)]
    public $taux;
}
