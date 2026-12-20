#include "ProjectXGameMode.h"
#include "LobbyCharacter.h"
#include "LobbyHUD.h"

AProjectXGameMode::AProjectXGameMode()
{
    DefaultPawnClass = ALobbyCharacter::StaticClass();
    HUDClass = ALobbyHUD::StaticClass();
}
