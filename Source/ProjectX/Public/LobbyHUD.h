#pragma once

#include "CoreMinimal.h"
#include "GameFramework/HUD.h"
#include "LobbyHUD.generated.h"

UCLASS()
class PROJECTX_API ALobbyHUD : public AHUD
{
    GENERATED_BODY()

protected:
    virtual void BeginPlay() override;
};
