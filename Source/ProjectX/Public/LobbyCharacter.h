#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Character.h"
#include "LobbyCharacter.generated.h"

class USpringArmComponent;
class UCameraComponent;
class UStaticMeshComponent;

UCLASS()
class PROJECTX_API ALobbyCharacter : public ACharacter
{
    GENERATED_BODY()

public:
    ALobbyCharacter();

protected:
    UPROPERTY(VisibleAnywhere, Category="Lobby")
    TObjectPtr<USpringArmComponent> CameraBoom;

    UPROPERTY(VisibleAnywhere, Category="Lobby")
    TObjectPtr<UCameraComponent> LobbyCamera;

    UPROPERTY(VisibleAnywhere, Category="Lobby")
    TObjectPtr<UStaticMeshComponent> Torso;

    UPROPERTY(VisibleAnywhere, Category="Lobby")
    TObjectPtr<UStaticMeshComponent> Head;

    UPROPERTY(VisibleAnywhere, Category="Lobby")
    TObjectPtr<UStaticMeshComponent> LeftArm;

    UPROPERTY(VisibleAnywhere, Category="Lobby")
    TObjectPtr<UStaticMeshComponent> RightArm;

    UPROPERTY(VisibleAnywhere, Category="Lobby")
    TObjectPtr<UStaticMeshComponent> LeftLeg;

    UPROPERTY(VisibleAnywhere, Category="Lobby")
    TObjectPtr<UStaticMeshComponent> RightLeg;
};
