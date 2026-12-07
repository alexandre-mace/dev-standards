<?php

declare(strict_types=1);

namespace App\Controller;

use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;

final class MeetingController extends AbstractController
{
    public function delete(int $id, Request $request): Response
    {
        if (!$this->isCsrfTokenValid('meeting-delete-'.$id, $request->getPayload()->getString('_token'))) {
            throw $this->createAccessDeniedException('Jeton de formulaire invalide.');
        }

        return new Response();
    }
}
