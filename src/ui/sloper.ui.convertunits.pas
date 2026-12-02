{
  OpenSloper - parametric sewing pattern drafting
  Copyright (C) 2026 The OpenSloper authors

  This program is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  This program is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see <https://www.gnu.org/licenses/>.
}

// The Convert Pattern Units dialog: the unit to convert to, and a row for
// each number the formulas leave open, to mark as a length or a number.
// Each mark is worked through again, so numbers that follow from it fill in.
// What it lists and says is Sloper.Editor.UnitChoice's, as the web editor's.
unit Sloper.UI.ConvertUnits;

{$mode ObjFPC}{$H+}

interface

uses
  Classes, Sloper.Core.Units, Sloper.Core.Pattern, Sloper.Core.UnitConvert;

// The unit chosen and the user's marks; False when cancelled
function ChooseUnitConversion(AOwner: TComponent; Pattern: TPattern; out ToUnits: TMeasureUnit; out Marks: TUnitMarkArray): boolean;

implementation

uses
  SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Graphics, ButtonPanel, Sloper.Editor.UnitChoice, Sloper.UI.Spacing;

const
  DIALOG_WIDTH = 640;
  DIALOG_HEIGHT = 480;
  CHOICE_WIDTH = 120;

type
  TConvertDialog = class(TForm)
  private
    FPattern: TPattern;
    FUnitBox: TComboBox;
    FUnits: TMeasureUnitArray;
    FRowsText: TLabel;
    FRows: TScrollBox;
    FButtons: TButtonPanel;
    FOpen: TConvertRowArray;
    FChoices: array of TComboBox;
    FUpdating: boolean;
    procedure AddRow(const Row: TConvertRow; Index: integer);
    procedure ChoiceChange(Sender: TObject);
    procedure Reanalyse;
  public
    constructor Create(AOwner: TComponent; APattern: TPattern); reintroduce;
    function ToUnits: TMeasureUnit;
    function Marks: TUnitMarkArray;
  end;

var
  StackTop: integer = 100000;

procedure StackBelow(Control: TControl);
begin
  Inc(StackTop, 1000);
  Control.Top := StackTop;
  Control.Align := alTop;
end;

function AddLabel(AParent: TWinControl; const ACaption: string): TLabel;
begin
  Result := TLabel.Create(AParent);
  Result.Parent := AParent;
  StackBelow(Result);
  Result.WordWrap := True;
  Result.BorderSpacing.Around := ControlGap;
  Result.Caption := ACaption;
end;

constructor TConvertDialog.Create(AOwner: TComponent; APattern: TPattern);
var
  Plan: TConvertPlan;
  AUnit: TMeasureUnit;
  Index: integer;
begin
  inherited CreateNew(AOwner);
  FPattern := APattern;
  Caption := rsConvertTitle;
  Position := poOwnerFormCenter;
  BorderStyle := bsSizeable;
  Width := DIALOG_WIDTH;
  Height := DIALOG_HEIGHT;
  FButtons := TButtonPanel.Create(Self);
  FButtons.Parent := Self;
  FButtons.ShowButtons := [pbOK, pbCancel];
  SpaceButtons(FButtons);
  FButtons.OKButton.Caption := rsConvertButton;
  AddLabel(Self, ConvertFromText(APattern));
  FUnitBox := TComboBox.Create(Self);
  FUnitBox.Parent := Self;
  StackBelow(FUnitBox);
  FUnitBox.Style := csDropDownList;
  FUnitBox.BorderSpacing.Left := ControlGap;
  FUnitBox.BorderSpacing.Right := ControlGap;
  FUnits := ConvertTargets(APattern);
  for AUnit in FUnits do
    FUnitBox.Items.Add(CONVERT_UNIT_CAPTIONS[AUnit]);
  FUnitBox.ItemIndex := 0;
  AddLabel(Self, rsConvertIntro);
  Plan := PlanConversion(APattern, nil);
  FOpen := Plan.Rows;
  if Plan.Skipped > 0 then
    AddLabel(Self, Format(rsConvertSkipped, [Plan.Skipped]));
  FRowsText := AddLabel(Self, ConvertRowsText(Plan));
  FRows := TScrollBox.Create(Self);
  FRows.Parent := Self;
  FRows.Align := alClient;
  FRows.BorderSpacing.Around := ControlGap;
  FRows.HorzScrollBar.Visible := False;
  FRows.Visible := Length(FOpen) > 0;
  FChoices := nil;
  SetLength(FChoices, Length(FOpen));
  for Index := 0 to High(FOpen) do
    AddRow(FOpen[Index], Index);
  Reanalyse;
end;

procedure TConvertDialog.AddRow(const Row: TConvertRow; Index: integer);
var
  Panel: TPanel;
  Description: TLabel;
  Role: TConvertRole;
begin
  Panel := TPanel.Create(Self);
  Panel.Parent := FRows;
  StackBelow(Panel);
  Panel.AutoSize := True;
  Panel.BevelOuter := bvNone;
  FChoices[Index] := TComboBox.Create(Self);
  FChoices[Index].Parent := Panel;
  FChoices[Index].Align := alRight;
  FChoices[Index].Width := CHOICE_WIDTH;
  FChoices[Index].Style := csDropDownList;
  for Role := Low(TConvertRole) to High(TConvertRole) do
    FChoices[Index].Items.Add(CONVERT_ROLE_CAPTIONS[Role]);
  FChoices[Index].ItemIndex := 0;
  FChoices[Index].Tag := Index;
  FChoices[Index].OnChange := @ChoiceChange;
  Description := TLabel.Create(Self);
  Description.Parent := Panel;
  Description.Align := alClient;
  Description.Layout := tlCenter;
  Description.BorderSpacing.Around := ControlGap;
  Description.Caption := Row.Caption;
end;

procedure TConvertDialog.ChoiceChange(Sender: TObject);
begin
  if FUpdating then
    Exit;
  // Choose... again hands the row back to what follows from the others
  FOpen[TComboBox(Sender).Tag].ByHand := TComboBox(Sender).ItemIndex > 0;
  Reanalyse;
end;

// The rows marked by hand, as marks
function TConvertDialog.Marks: TUnitMarkArray;
var
  Index: integer;
begin
  Result := nil;
  for Index := 0 to High(FOpen) do
    if FOpen[Index].ByHand then
      Insert(MarkFor(FOpen[Index].Number, TConvertRole(FChoices[Index].ItemIndex) = crLength), Result, Length(Result));
end;

// Shows what follows from the marks in the rows not marked by hand, and lets
// Convert go once nothing is open
procedure TConvertDialog.Reanalyse;
var
  Plan: TConvertPlan;
  Index: integer;
begin
  Plan := PlanConversion(FPattern, Marks);
  FUpdating := True;
  for Index := 0 to High(FOpen) do
    if not FOpen[Index].ByHand and (Index <= High(Plan.Rows)) then
      FChoices[Index].ItemIndex := Ord(Plan.Rows[Index].Role);
  FUpdating := False;
  FButtons.OKButton.Enabled := Plan.Ready;
end;

function TConvertDialog.ToUnits: TMeasureUnit;
begin
  Result := FUnits[FUnitBox.ItemIndex];
end;

function ChooseUnitConversion(AOwner: TComponent; Pattern: TPattern; out ToUnits: TMeasureUnit; out Marks: TUnitMarkArray): boolean;
var
  Dialog: TConvertDialog;
begin
  Dialog := TConvertDialog.Create(AOwner, Pattern);
  try
    Result := Dialog.ShowModal = mrOk;
    ToUnits := Dialog.ToUnits;
    Marks := Dialog.Marks;
  finally
    FreeAndNil(Dialog);
  end;
end;

end.
