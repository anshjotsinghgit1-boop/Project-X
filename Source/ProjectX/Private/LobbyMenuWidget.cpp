#include "LobbyMenuWidget.h"
#include "Components/Button.h"
#include "Components/CanvasPanel.h"
#include "Components/CanvasPanelSlot.h"
#include "Components/TextBlock.h"
#include "Blueprint/WidgetTree.h"

void ULobbyMenuWidget::NativeConstruct()
{
    Super::NativeConstruct();

    RootCanvas = WidgetTree->ConstructWidget<UCanvasPanel>(UCanvasPanel::StaticClass(), TEXT("LobbyRoot"));
    WidgetTree->RootWidget = RootCanvas;

    auto AddText = [this](const FString& Text, const FVector2D& Position, const FVector2D& Size, int32 FontSize)
    {
        UTextBlock* Label = WidgetTree->ConstructWidget<UTextBlock>(UTextBlock::StaticClass());
        Label->SetText(FText::FromString(Text));
        FSlateFontInfo Font = Label->GetFont();
        Font.Size = FontSize;
        Label->SetFont(Font);
        Label->SetColorAndOpacity(FSlateColor(FLinearColor::White));
        UCanvasPanelSlot* Slot = RootCanvas->AddChildToCanvas(Label);
        Slot->SetPosition(Position);
        Slot->SetSize(Size);
        return Label;
    };

    AddText(TEXT("PROJECT  X"), FVector2D(48, 34), FVector2D(360, 64), 34);
    AddText(TEXT("BATTLE  •  SURVIVE  •  EXPLORE"), FVector2D(52, 94), FVector2D(420, 32), 14);
    StatusText = AddText(TEXT("LOBBY READY"), FVector2D(52, 150), FVector2D(420, 32), 16);

    auto AddMenuButton = [this](const FString& Caption, const FVector2D& Position, const FVector2D& Size, bool bPrimary)
    {
        UButton* Button = WidgetTree->ConstructWidget<UButton>(UButton::StaticClass());
        UTextBlock* Label = WidgetTree->ConstructWidget<UTextBlock>(UTextBlock::StaticClass());
        Label->SetText(FText::FromString(Caption));
        FSlateFontInfo Font = Label->GetFont();
        Font.Size = bPrimary ? 23 : 17;
        Label->SetFont(Font);
        Button->AddChild(Label);
        UCanvasPanelSlot* Slot = RootCanvas->AddChildToCanvas(Button);
        Slot->SetAnchors(FAnchors(0.5f, 1.0f));
        Slot->SetAlignment(FVector2D(0.5f, 1.0f));
        Slot->SetPosition(Position);
        Slot->SetSize(Size);
        return Button;
    };

    UButton* PlayButton = AddMenuButton(TEXT("PLAY"), FVector2D(-420, -48), FVector2D(250, 68), true);
    PlayButton->OnClicked.AddDynamic(this, &ULobbyMenuWidget::OnPlayPressed);
    AddMenuButton(TEXT("CHARACTER"), FVector2D(-145, -48), FVector2D(175, 56), false);
    AddMenuButton(TEXT("INVENTORY"), FVector2D(45, -48), FVector2D(165, 56), false);
    AddMenuButton(TEXT("SETTINGS"), FVector2D(225, -48), FVector2D(150, 56), false);
}

void ULobbyMenuWidget::OnPlayPressed()
{
    if (StatusText)
    {
        StatusText->SetText(FText::FromString(TEXT("PLAY SELECTED — MATCHMAKING COMING NEXT")));
    }
}
