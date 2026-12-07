<?php

declare(strict_types=1);

namespace App\Controller;

use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\ExpressionLanguage\Expression;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Security\Http\Attribute\IsCsrfTokenValid;
use Symfony\Component\Security\Http\Exception\InvalidCsrfTokenException;

final class MeetingController extends AbstractController
{
    // Avant 8.2, chaque action appelait $this->isCsrfTokenValid() elle-même.
    #[IsCsrfTokenValid(new Expression('"meeting-delete-" ~ args["id"]'))]
    public function delete(int $id, ?InvalidCsrfTokenException $expired = null): Response
    {
        return new Response(null === $expired ? 'supprimé' : 'expiré');
    }
}
