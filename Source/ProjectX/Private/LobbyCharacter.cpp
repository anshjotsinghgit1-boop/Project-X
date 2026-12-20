#include "LobbyCharacter.h"
#include "Camera/CameraComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/StaticMeshComponent.h"
#include "GameFramework/SpringArmComponent.h"
#include "UObject/ConstructorHelpers.h"

ALobbyCharacter::ALobbyCharacter()
{
    PrimaryActorTick.bCanEverTick = false;
    bUseControllerRotationYaw = false;
    GetCharacterMovement()->bOrientRotationToMovement = false;
    GetMesh()->SetHiddenInGame(true);

    static ConstructorHelpers::FObjectFinder<UStaticMesh> CubeMesh(TEXT("/Engine/BasicShapes/Cube.Cube"));
    static ConstructorHelpers::FObjectFinder<UStaticMesh> SphereMesh(TEXT("/Engine/BasicShapes/Sphere.Sphere"));

    auto MakePart = [this](const TCHAR* Name, UStaticMesh* Mesh, const FVector& Location, const FVector& Scale)
    {
        UStaticMeshComponent* Part = CreateDefaultSubobject<UStaticMeshComponent>(FName(Name));
        Part->SetupAttachment(GetCapsuleComponent());
        Part->SetRelativeLocation(Location);
        Part->SetRelativeScale3D(Scale);
        Part->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Part->SetCastShadow(true);
        if (Mesh) Part->SetStaticMesh(Mesh);
        return Part;
    };

    UStaticMesh* Cube = CubeMesh.Succeeded() ? CubeMesh.Object : nullptr;
    UStaticMesh* Sphere = SphereMesh.Succeeded() ? SphereMesh.Object : Cube;

    Torso = MakePart(TEXT("LobbyTorso"), Cube, FVector(0, 0, 8), FVector(0.42f, 0.25f, 0.62f));
    Head = MakePart(TEXT("LobbyHead"), Sphere, FVector(0, 0, 83), FVector(0.22f, 0.22f, 0.22f));
    LeftArm = MakePart(TEXT("LobbyLeftArm"), Cube, FVector(0, -48, 16), FVector(0.16f, 0.16f, 0.48f));
    RightArm = MakePart(TEXT("LobbyRightArm"), Cube, FVector(0, 48, 16), FVector(0.16f, 0.16f, 0.48f));
    LeftLeg = MakePart(TEXT("LobbyLeftLeg"), Cube, FVector(0, -20, -62), FVector(0.19f, 0.19f, 0.48f));
    RightLeg = MakePart(TEXT("LobbyRightLeg"), Cube, FVector(0, 20, -62), FVector(0.19f, 0.19f, 0.48f));

    CameraBoom = CreateDefaultSubobject<USpringArmComponent>(TEXT("LobbyCameraBoom"));
    CameraBoom->SetupAttachment(GetCapsuleComponent());
    CameraBoom->TargetArmLength = 360.0f;
    CameraBoom->SetRelativeLocation(FVector(0, 0, 35));
    CameraBoom->SetRelativeRotation(FRotator(-4.0f, 180.0f, 0.0f));
    CameraBoom->bDoCollisionTest = false;

    LobbyCamera = CreateDefaultSubobject<UCameraComponent>(TEXT("LobbyCamera"));
    LobbyCamera->SetupAttachment(CameraBoom);
    LobbyCamera->bUsePawnControlRotation = false;
}
