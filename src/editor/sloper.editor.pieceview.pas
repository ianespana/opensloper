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

// The View menu's commands for overlapping pieces: hiding, isolating and the
// drawing order. They change the pattern's view, outside undo, and say what to
// select and show afterwards, as Sloper.Editor.SelectionEdits does.
unit Sloper.Editor.PieceView;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Sloper.Core.Draft, Sloper.Core.Piece, Sloper.Core.Pattern, Sloper.Document.PatternDocument,
  Sloper.Editor.SelectionEdits;

type
  // In menu order
  TPieceViewCommand = (pvHide, pvShowAll, pvIsolate, pvBringToFront, pvSendToBack);

const
  // As the API names them
  PIECE_VIEW_NAMES: array[TPieceViewCommand] of string = ('hide', 'showAll', 'isolate', 'bringToFront', 'sendToBack');

// Isolate is a toggle: with a piece isolated it shows everything again
function RunPieceView(Document: TPatternDocument; const Selection: TStringArray; Command: TPieceViewCommand): TSelectionEdit;
// "Hide Piece", as the Icons page names it, and what it does
function PieceViewCaption(Command: TPieceViewCommand): string;
function PieceViewHint(Command: TPieceViewCommand): string;
function SelectedPieces(Pattern: TPattern; const Selection: TStringArray): TPieceObjectArray;

resourcestring
  rsPieceNoneSelected = 'Select a piece first';
  rsPieceIsolateOne = 'Select one piece to isolate';
  rsPiecesHiddenNow = 'Hid %s; View → Show All Pieces brings it back';
  rsPiecesShownNow = 'Every piece is shown';
  rsPieceIsolatedNow = 'Working on %s alone; press Escape or choose View → Isolate Piece again to see everything';
  rsPieceIsolationEnded = 'Showing everything';
  rsPiecesBroughtToFront = 'Brought %s to the front';
  rsPiecesSentToBack = 'Sent %s to the back';

implementation

uses
  StrUtils, Sloper.Core.Evaluator, Sloper.Core.IconSet;

function SelectedPieces(Pattern: TPattern; const Selection: TStringArray): TPieceObjectArray;
var
  Key: string;
  Node: TEvalNode;
begin
  Result := nil;
  for Key in Selection do
  begin
    Node := Pattern.FindNode(Key);
    if Node is TPieceObject then
      Insert(TPieceObject(Node), Result, Length(Result));
  end;
end;

// The names of the pieces, for the status bar
function PieceNames(const Pieces: TPieceObjectArray): string;
var
  Piece: TPieceObject;
begin
  Result := '';
  for Piece in Pieces do
  begin
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + Piece.DisplayName;
  end;
end;

function Refused(const Reason: string): TSelectionEdit;
begin
  Result := Default(TSelectionEdit);
  Result.Message := Reason;
end;

function Changed(Document: TPatternDocument; const Message: string): TSelectionEdit;
begin
  Result := Default(TSelectionEdit);
  Result.Done := True;
  Result.Message := Message;
  Document.ViewChanged;
end;

// What went out of sight leaves the selection; what only an isolated piece
// left faint can stay after hiding, but not after isolating
function ChangedKeeping(Document: TPatternDocument; const Selection: TStringArray; NeedActive: boolean; const Message: string): TSelectionEdit;
var
  Key: string;
  Node: TEvalNode;
  Kept: TStringArray;
begin
  Kept := nil;
  for Key in Selection do
  begin
    Node := Document.Pattern.FindNode(Key);
    if not (Node is TDraftObject) or Document.Pattern.IsHidden(TDraftObject(Node)) then
      Continue;
    if not NeedActive or Document.Pattern.IsActive(TDraftObject(Node)) then
      Insert(Key, Kept, Length(Kept));
  end;
  Result := Changed(Document, Message);
  Result.Reselect := True;
  Result.Selection := Kept;
end;

// What only the pieces use goes with them; they still print
function HidePieces(Document: TPatternDocument; const Selection: TStringArray): TSelectionEdit;
var
  Pieces: TPieceObjectArray;
  Piece: TPieceObject;
begin
  Pieces := SelectedPieces(Document.Pattern, Selection);
  if Length(Pieces) = 0 then
    Exit(Refused(rsPieceNoneSelected));
  for Piece in Pieces do
    Document.Pattern.SetPieceHidden(Piece, True);
  Result := ChangedKeeping(Document, Selection, False, Format(rsPiecesHiddenNow, [PieceNames(Pieces)]));
end;

function IsolatePiece(Document: TPatternDocument; const Selection: TStringArray): TSelectionEdit;
var
  Pieces: TPieceObjectArray;
begin
  if Assigned(Document.Pattern.IsolatedPiece) then
  begin
    Document.Pattern.View.Isolated := '';
    Exit(Changed(Document, rsPieceIsolationEnded));
  end;
  Pieces := SelectedPieces(Document.Pattern, Selection);
  if Length(Pieces) <> 1 then
    Exit(Refused(rsPieceIsolateOne));
  Document.Pattern.SetPieceHidden(Pieces[0], False);
  Document.Pattern.View.Isolated := Pieces[0].Key;
  Result := ChangedKeeping(Document, Selection, True, Format(rsPieceIsolatedNow, [Pieces[0].DisplayName]));
end;

// In the order they were drawn, so they keep it among themselves
function BringPiecesToFront(Document: TPatternDocument; const Selection: TStringArray): TSelectionEdit;
var
  Pieces: TPieceObjectArray;
  Piece: TPieceObject;
begin
  Pieces := SelectedPieces(Document.Pattern, Selection);
  if Length(Pieces) = 0 then
    Exit(Refused(rsPieceNoneSelected));
  for Piece in Document.Pattern.PiecesInDrawOrder do
    if IndexStr(Piece.Key, Selection) >= 0 then
      Document.Pattern.BringToFront(Piece);
  Result := Changed(Document, Format(rsPiecesBroughtToFront, [PieceNames(Pieces)]));
end;

function SendPiecesToBack(Document: TPatternDocument; const Selection: TStringArray): TSelectionEdit;
var
  Pieces, Order: TPieceObjectArray;
  Index: integer;
begin
  Pieces := SelectedPieces(Document.Pattern, Selection);
  if Length(Pieces) = 0 then
    Exit(Refused(rsPieceNoneSelected));
  Order := Document.Pattern.PiecesInDrawOrder;
  for Index := High(Order) downto 0 do
    if IndexStr(Order[Index].Key, Selection) >= 0 then
      Document.Pattern.SendToBack(Order[Index]);
  Result := Changed(Document, Format(rsPiecesSentToBack, [PieceNames(Pieces)]));
end;

function RunPieceView(Document: TPatternDocument; const Selection: TStringArray; Command: TPieceViewCommand): TSelectionEdit;
begin
  case Command of
    pvHide: Result := HidePieces(Document, Selection);
    pvShowAll:
    begin
      Document.Pattern.ShowAllPieces;
      Result := Changed(Document, rsPiecesShownNow);
    end;
    pvIsolate: Result := IsolatePiece(Document, Selection);
    pvBringToFront: Result := BringPiecesToFront(Document, Selection);
    pvSendToBack: Result := SendPiecesToBack(Document, Selection);
  end;
end;

function PieceViewCaption(Command: TPieceViewCommand): string;
begin
  case Command of
    pvHide: Result := rsIconHidePiece;
    pvShowAll: Result := rsIconShowPieces;
    pvIsolate: Result := rsIconIsolate;
    pvBringToFront: Result := rsIconBringToFront;
    pvSendToBack: Result := rsIconSendToBack;
  end;
end;

function PieceViewHint(Command: TPieceViewCommand): string;
begin
  case Command of
    pvHide: Result := rsIconHidePieceText;
    pvShowAll: Result := rsIconShowPiecesText;
    pvIsolate: Result := rsIconIsolateText;
    pvBringToFront: Result := rsIconBringToFrontText;
    pvSendToBack: Result := rsIconSendToBackText;
  end;
end;

end.
