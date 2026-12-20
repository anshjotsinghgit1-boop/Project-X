#include "LobbyHUD.h"
#include "LobbyMenuWidget.h"
#include "Blueprint/UserWidget.h"
#include "GameFramework/PlayerController.h"

void ALobbyHUD::BeginPlay()
{
    Super::BeginPlay();

    if (APlayerController* PC = GetOwningPlayerController())
    {
        if (ULobbyMenuWidget* Menu = CreateWidget<ULobbyMenuWidget>(PC, ULobbyMenuWidget::StaticClass()))
        {
            Menu->AddToViewport(20);
            PC->bShowMouseCursor = true;
            FInputModeGameAndUI InputMode;
            InputMode.SetWidgetToFocus(Menu->TakeWidget());
            InputMode.SetHideCursorDuringCapture(false);
            PC->SetInputMode(InputMode);
        }
    }
}
