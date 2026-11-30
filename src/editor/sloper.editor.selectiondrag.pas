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

// Moving a selection as one shape, for the canvas's drags and the arrow keys
// of both editors. What follows something else that moves is left to follow,
// so nothing moves twice, and what cannot move refuses the whole move. A
// point along an edge that does not move with it slides along it.
unit Sloper.Editor.SelectionDrag;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Math, Sloper.Core.Geometry, Sloper.Core.Units, Sloper.Core.Evaluator, Sloper.Core.Draft, Sloper.Core.Note, Sloper.Core.Drag,
  Sloper.Core.Pattern;

type
  // A point or note to move
  TDragItem = record
    Key: string;
    // Where it was when the move began; a note's top left
    Start: TVec2;
    // It reads another item, so the pattern is worked out before it is moved
    ReadsItem: boolean;
    // Moved by its own fields; otherwise it follows other items
    Moves: boolean;
  end;

  TSelectionDrag = class
  private
    FPattern: TPattern;
    FItems: array of TDragItem;
    // The only one to move, dragged as on its own
    FSingle: boolean;
    FKeepFormulas: boolean;
    // A formula keeps the whole move off this axis
    FBlockedX, FBlockedY: boolean;
    // The item whose number lands on the drag step, or -1 for none
    FReference: integer;
    // That item's numbers when the move began (mm), and their steps
    FReferenceStart, FReferenceStep: TVec2;
    // Something was set since the pattern was last worked out
    FStale: boolean;
    function AddNode(Node: TEvalNode; const Visited: TEvalNodeArray; out Reason: string): boolean;
    function AddItem(Node: TEvalNode): boolean;
    function IndexOf(const Key: string): integer;
    procedure SortItems;
    function ItemAt(Index: integer): TVec2;
    // The way the item still has to go to be Offset from where it began
    function Remaining(Index: integer; const Offset: TVec2): TVec2;
    function TryMove(out Reason: string): boolean;
    function MoveItem(Index: integer; const Way: TVec2; out Reason: string): boolean;
    function MovePolar(Point: TOffsetPoint; const Target: TVec2; out Reason: string): boolean;
    function MoveField(Target: TDraftObject; const FieldName: string; Way: double; out Reason: string): boolean;
    function CheckMoves(Index: integer; const Way: TVec2; out Reason: string): boolean;
    procedure ChooseReference(const PressKey: string);
    function RoundedOffset(const Offset: TVec2): TVec2;
  public
    constructor Create(APattern: TPattern);
    // Works out what moves when Selection does, pressed at PressKey ('' for
    // none). Call inside a document change; nothing is changed afterwards.
    // False when it cannot move, with the Reason, or '' when nothing selected
    // is a point, a note or an edge.
    function Start(const Selection: TStringArray; const PressKey: string; KeepFormulas: boolean; out Reason: string): boolean;
    // Moves everything to Offset (mm) from where it began, rounded so that
    // what was pressed lands on the drag step. Evaluate afterwards.
    function MoveTo(const Offset: TVec2; out Reason: string): boolean;
    // The path the move keeps to, when a formula keeps it to one direction
    function Guide: TFieldGuide;
  end;

// Where a point, a note or an edge is, to say how far it was dragged: an
// edge where it starts. False for anything else.
function DragAnchor(Node: TEvalNode; out At: TVec2): boolean;
// True when a drag from the object with PressKey moves the selection rather
// than that alone: it is selected, and an edge or one of several
function DragsSelection(Pattern: TPattern; const Selection: TStringArray; const PressKey: string): boolean;

resourcestring
  rsSelectionMove = 'Move selection';

implementation

uses
  Generics.Collections, Sloper.Core.FormulaLexer, Sloper.Core.Transform;

type
  TEvalNodeSet = specialize THashSet<TEvalNode>;

const
  // Numbers set so the shape is kept, rather than rounded to the drag step:
  // enough that nothing moves apart, with no noise of binary arithmetic
  EXACT_DECIMALS = 6;
  // A length and angle worked out from where a point goes
  POLAR_DECIMALS = 4;
  // How far Start moves things to see what follows (mm): different across
  // and down, so a follower of one only is found
  TRIAL_OFFSET: TVec2 = (X: 1; Y: 0.7);

function DragAnchor(Node: TEvalNode; out At: TVec2): boolean;
begin
  Result := True;
  At := Vec2(0, 0);
  if Node is TNoteObject then
    At := TNoteObject(Node).Position
  else if Node is TPointObject then
    At := TPointObject(Node).Position
  else if (Node is TEdgeObject) and Node.HasResult then
    At := TEdgeObject(Node).PointAtLength(0)
  else
    Result := False;
end;

function DragsSelection(Pattern: TPattern; const Selection: TStringArray; const PressKey: string): boolean;
var
  Key: string;
  Node: TEvalNode;
begin
  for Key in Selection do
    if Key = PressKey then
    begin
      Node := Pattern.FindNode(Key);
      Exit((Node is TEdgeObject) or (Length(Selection) > 1) and ((Node is TPointObject) or (Node is TNoteObject)));
    end;
  Result := False;
end;

function Contains(const Nodes: TEvalNodeArray; Node: TEvalNode): boolean;
var
  Known: TEvalNode;
begin
  for Known in Nodes do
    if Known = Node then
      Exit(True);
  Result := False;
end;

// The unit a plain number in the field is written in
function FieldUnits(Pattern: TPattern; Target: TDraftObject; const FieldName: string): TMeasureUnit;
begin
  Result := Pattern.Units;
  // TNumberSuffix follows TMeasureUnit after nsNone
  if Target.Field(FieldName).LiteralSuffix <> nsNone then
    Result := TMeasureUnit(Ord(Target.Field(FieldName).LiteralSuffix) - 1);
end;

// The fields a drag of the point or note writes
function ItemFields(Node: TEvalNode): TStringArray;
begin
  if Node is TNoteObject then
    Result := TNoteObject(Node).PlaceFields
  else
    Result := DragFields(TPointObject(Node));
end;

// Every formula of the object, to put back with RestoreFields
function FieldTexts(Pattern: TPattern; Target: TDraftObject): TStringArray;
var
  Index: integer;
begin
  Result := nil;
  SetLength(Result, Target.FieldCount);
  for Index := 0 to Target.FieldCount - 1 do
    Result[Index] := Pattern.FormulaText(Target, Target.Fields[Index].Name);
end;

procedure RestoreFields(Pattern: TPattern; Target: TDraftObject; const Texts: TStringArray);
var
  Index: integer;
begin
  for Index := 0 to Target.FieldCount - 1 do
    if Pattern.FormulaText(Target, Target.Fields[Index].Name) <> Texts[Index] then
      Pattern.SetFormula(Target, Target.Fields[Index].Name, Texts[Index]);
end;

constructor TSelectionDrag.Create(APattern: TPattern);
begin
  FPattern := APattern;
  FReference := -1;
end;

function TSelectionDrag.IndexOf(const Key: string): integer;
begin
  for Result := 0 to High(FItems) do
    if FItems[Result].Key = Key then
      Exit;
  Result := -1;
end;

// False when it is there already, or was never worked out
function TSelectionDrag.AddItem(Node: TEvalNode): boolean;
var
  Item: TDragItem;
begin
  Result := (Node is TDraftObject) and Node.HasResult and (IndexOf(Node.Key) < 0);
  if not Result then
    Exit;
  Item := Default(TDragItem);
  Item.Key := Node.Key;
  DragAnchor(Node, Item.Start);
  Insert(Item, FItems, Length(FItems));
end;

// Adds a point or note, or the points an edge is drawn through; a split part
// moves with the edge it is of. False, with the Reason, for a locked edge and
// one that only follows others.
function TSelectionDrag.AddNode(Node: TEvalNode; const Visited: TEvalNodeArray; out Reason: string): boolean;
var
  Key: string;
begin
  Reason := '';
  Result := True;
  if (Node is TPointObject) or (Node is TNoteObject) then
  begin
    AddItem(Node);
    Exit;
  end;
  if not (Node is TEdgeObject) or Contains(Visited, Node) then
    Exit;
  if FPattern.IsLocked(Node) then
  begin
    Reason := Format(rsDragLocked, [Node.DisplayName]);
    Exit(False);
  end;
  if (Node is TOffsetEdge) or (Node is TCornerArc) or (Node is TEdgeCopy) then
    Exit;
  if Node is TSplitPart then
  begin
    AddItem(FPattern.FindNode(TSplitPart(Node).Point));
    Exit(AddNode(FPattern.FindNode(TSplitPart(Node).Source), Concat(Visited, [Node]), Reason));
  end;
  if Node is TCurvePathObject then
    for Key in TCurvePathObject(Node).NodeKeys do
      AddItem(FPattern.FindNode(Key))
  else
  begin
    AddItem(FPattern.FindNode(TEdgeObject(Node).StartKey));
    AddItem(FPattern.FindNode(TEdgeObject(Node).EndKey));
  end;
end;

// Items after those they read, each marked when it reads one
procedure TSelectionDrag.SortItems;
var
  Sorted: array of TDragItem;
  Node, Dep: TEvalNode;
  ItemIndex: integer;
  // Nodes that are items, or read one through others
  Reads: TEvalNodeSet;
  ReadsItem: boolean;
begin
  Sorted := nil;
  Reads := TEvalNodeSet.Create;
  try
    for Node in FPattern.Evaluator.Order do
    begin
      ReadsItem := False;
      for Dep in Node.Deps do
        ReadsItem := ReadsItem or Reads.Contains(Dep);
      ItemIndex := IndexOf(Node.Key);
      if ItemIndex >= 0 then
      begin
        FItems[ItemIndex].ReadsItem := ReadsItem;
        Insert(FItems[ItemIndex], Sorted, Length(Sorted));
      end;
      if ReadsItem or (ItemIndex >= 0) then
        Reads.Add(Node);
    end;
  finally
    FreeAndNil(Reads);
  end;
  // What is in no order, such as a repeat's unused point, only follows
  FItems := Sorted;
end;

function TSelectionDrag.ItemAt(Index: integer): TVec2;
begin
  DragAnchor(FPattern.FindNode(FItems[Index].Key), Result);
end;

function TSelectionDrag.Remaining(Index: integer; const Offset: TVec2): TVec2;
begin
  if FItems[Index].ReadsItem and FStale then
  begin
    FPattern.Evaluate;
    FStale := False;
  end;
  Result := FItems[Index].Start + Offset - ItemAt(Index);
end;

// A length field by Way (mm): a plain number exactly, a formula as a drag
// that keeps it does
function TSelectionDrag.MoveField(Target: TDraftObject; const FieldName: string; Way: double; out Reason: string): boolean;
var
  Value: double;
  Text: string;
begin
  Reason := '';
  if Abs(Way) <= DEFAULT_TOLERANCE then
    Exit(True);
  if not FPattern.FieldValue(Target, FieldName, Value) then
  begin
    Reason := Format(rsDragFormulaFails, [Target.DisplayName]);
    Exit(False);
  end;
  Value := Value * MILLIMETRES_PER_UNIT[FPattern.Units] + Way;
  if Target.Field(FieldName).IsLiteral then
    Text := RoundedText(Value / MILLIMETRES_PER_UNIT[FieldUnits(FPattern, Target, FieldName)], EXACT_DECIMALS) +
      NUMBER_SUFFIX_NAMES[Target.Field(FieldName).LiteralSuffix]
  else
    Text := KeptFormulaText(FPattern, Target, FieldName, Value);
  Result := FPattern.SetFormula(Target, FieldName, Text);
  if not Result then
    Reason := FPattern.LastError;
end;

function TSelectionDrag.MovePolar(Point: TOffsetPoint; const Target: TVec2; out Reason: string): boolean;
var
  Base: TVec2;
  FieldName, Text: string;
  Value: double;
begin
  Reason := '';
  Base := TPointObject(FPattern.FindNode(Point.Base)).Position;
  for FieldName in DragFields(Point) do
  begin
    if FieldName = 'length' then
      Value := Distance(Base, Target)
    // On its base it has no direction, so the angle stays
    else if Distance(Base, Target) <= DEFAULT_TOLERANCE then
      Continue
    else
      Value := AngleBetween(Base, Target);
    if not Point.Field(FieldName).IsLiteral then
      Text := KeptFormulaText(FPattern, Point, FieldName, Value)
    else if FieldName = 'length' then
      Text := RoundedText(Value / MILLIMETRES_PER_UNIT[FieldUnits(FPattern, Point, FieldName)], POLAR_DECIMALS) +
        NUMBER_SUFFIX_NAMES[Point.Field(FieldName).LiteralSuffix]
    else
      Text := RoundedText(Value, POLAR_DECIMALS);
    if not FPattern.SetFormula(Point, FieldName, Text) then
    begin
      Reason := FPattern.LastError;
      Exit(False);
    end;
  end;
  Result := True;
end;

// Along each axis by Way, or where the item's kind allows
function TSelectionDrag.MoveItem(Index: integer; const Way: TVec2; out Reason: string): boolean;
var
  Node: TEvalNode;
  Fields: TStringArray;
begin
  Node := FPattern.FindNode(FItems[Index].Key);
  FStale := True;
  if Node is TAlongEdgePoint then
    Exit(DragPoint(FPattern, TPointObject(Node), ItemAt(Index) + Way, Reason, FKeepFormulas));
  if (Node is TOffsetPoint) and (TOffsetPoint(Node).Mode = omPolar) then
    Exit(MovePolar(TOffsetPoint(Node), ItemAt(Index) + Way, Reason));
  Fields := ItemFields(Node);
  Result := MoveField(TDraftObject(Node), Fields[0], Way.X, Reason) and MoveField(TDraftObject(Node), Fields[1], Way.Y, Reason);
end;

// Notes the axis a formula keeps the item off, when it has to move along it.
// False, with the Reason, when
// it cannot move at all.
function TSelectionDrag.CheckMoves(Index: integer; const Way: TVec2; out Reason: string): boolean;
var
  Node: TEvalNode;
  Fields: TStringArray;
  FreeX, FreeY: boolean;
begin
  Node := FPattern.FindNode(FItems[Index].Key);
  if FKeepFormulas or (Node is TAlongEdgePoint) then
  begin
    if Node is TNoteObject then
      Result := CanDragNote(FPattern, TNoteObject(Node), Reason, FKeepFormulas)
    else
      Result := CanDrag(FPattern, TPointObject(Node), Reason, FKeepFormulas);
    Exit;
  end;
  Reason := Format(rsDragLocked, [Node.DisplayName]);
  if FPattern.IsLocked(Node) then
    Exit(False);
  Reason := Format(rsDragFormula, [Node.DisplayName]);
  Fields := ItemFields(Node);
  FreeX := Node.Field(Fields[0]).IsLiteral;
  FreeY := Node.Field(Fields[1]).IsLiteral;
  // Its length and angle both change
  if (Node is TOffsetPoint) and (TOffsetPoint(Node).Mode = omPolar) then
    Exit(FreeX and FreeY);
  // Not along an axis it follows others on
  FreeX := FreeX or (Abs(Way.X) <= DEFAULT_TOLERANCE);
  FreeY := FreeY or (Abs(Way.Y) <= DEFAULT_TOLERANCE);
  FBlockedX := FBlockedX or not FreeX;
  FBlockedY := FBlockedY or not FreeY;
  Result := not (FBlockedX and FBlockedY);
end;

// Moves everything a little to see what follows; the caller puts it back
function TSelectionDrag.TryMove(out Reason: string): boolean;
var
  Index: integer;
  Node: TEvalNode;
  Way: TVec2;
begin
  Reason := '';
  for Index := 0 to High(FItems) do
  begin
    Node := FPattern.FindNode(FItems[Index].Key);
    // Placed by others, it is left to follow them
    if (Node is TPointObject) and (Length(DragFields(TPointObject(Node))) = 0) then
      Continue;
    Way := Remaining(Index, TRIAL_OFFSET);
    if Way.Length <= DEFAULT_TOLERANCE then
      Continue;
    if not CheckMoves(Index, Way, Reason) then
      Exit(False);
    FItems[Index].Moves := True;
    if not MoveItem(Index, Way, Reason) then
      Exit(False);
  end;
  Result := True;
end;

// What was pressed, or an edge's first point, or else the first item, as far
// as its numbers can be on the drag step
procedure TSelectionDrag.ChooseReference(const PressKey: string);
var
  Index: integer;
  Node: TEvalNode;
  Fields: TStringArray;
  Value: double;

  function UsableItem(AIndex: integer): boolean;
  begin
    Result := (AIndex >= 0) and FItems[AIndex].Moves and not (FPattern.FindNode(FItems[AIndex].Key) is TAlongEdgePoint);
  end;

  // Sets one axis' start and step; a formula or a polar number has none, so
  // the move itself is rounded
  procedure ReadField(const FieldName: string; out AStart, AStep: double);
  var
    Units: TMeasureUnit;
  begin
    AStart := 0;
    Units := FPattern.Units;
    if not ((Node is TOffsetPoint) and (TOffsetPoint(Node).Mode = omPolar)) and Node.Field(FieldName).IsLiteral and
      FPattern.FieldValue(Node, FieldName, Value) then
    begin
      AStart := Value * MILLIMETRES_PER_UNIT[Units];
      Units := FieldUnits(FPattern, TDraftObject(Node), FieldName);
    end;
    AStep := IntPower(10, -DRAG_UNIT_DECIMALS[Units]) * MILLIMETRES_PER_UNIT[Units];
  end;

begin
  FReference := IndexOf(PressKey);
  Node := FPattern.FindNode(PressKey);
  if Node is TEdgeObject then
    FReference := IndexOf(TEdgeObject(Node).StartKey);
  if not UsableItem(FReference) then
  begin
    FReference := -1;
    for Index := High(FItems) downto 0 do
      if UsableItem(Index) then
        FReference := Index;
  end;
  if FReference < 0 then
    Exit;
  Node := FPattern.FindNode(FItems[FReference].Key);
  Fields := ItemFields(Node);
  ReadField(Fields[0], FReferenceStart.X, FReferenceStep.X);
  ReadField(Fields[1], FReferenceStart.Y, FReferenceStep.Y);
end;

function TSelectionDrag.Start(const Selection: TStringArray; const PressKey: string; KeepFormulas: boolean; out Reason: string): boolean;
var
  Key: string;
  Node, Edge: TEvalNode;
  Index, FieldIndex: integer;
  Saved: array of TStringArray;
begin
  FKeepFormulas := KeepFormulas;
  Edge := nil;
  Reason := '';
  for Key in Selection do
  begin
    Node := FPattern.FindNode(Key);
    if Node is TEdgeObject then
      Edge := Node;
    if not AddNode(Node, nil, Reason) then
      Exit(False);
  end;
  if Length(FItems) = 0 then
  begin
    if Assigned(Edge) then
      Reason := Format(rsDragPlaced, [Edge.DisplayName]);
    Exit(False);
  end;
  if Length(FItems) = 1 then
  begin
    FSingle := True;
    Node := FPattern.FindNode(FItems[0].Key);
    if Node is TNoteObject then
      Exit(CanDragNote(FPattern, TNoteObject(Node), Reason, KeepFormulas));
    Exit(CanDrag(FPattern, TPointObject(Node), Reason, KeepFormulas));
  end;
  Node := FPattern.FindNode(FItems[0].Key);
  SortItems;
  Saved := nil;
  SetLength(Saved, Length(FItems));
  for Index := 0 to High(FItems) do
    Saved[Index] := FieldTexts(FPattern, TDraftObject(FPattern.FindNode(FItems[Index].Key)));
  Result := TryMove(Reason);
  for Index := 0 to High(FItems) do
    RestoreFields(FPattern, TDraftObject(FPattern.FindNode(FItems[Index].Key)), Saved[Index]);
  FPattern.Evaluate;
  FStale := False;
  if not Result then
    Exit;
  ChooseReference(PressKey);
  for Index := 0 to High(FItems) do
    if FItems[Index].Moves then
      Exit(True);
  // Everything is placed by others
  if not (Node is TPointObject) or CanDrag(FPattern, TPointObject(Node), Reason, KeepFormulas) then
    Reason := Format(rsDragPlaced, [Node.DisplayName]);
  Result := False;
end;

function TSelectionDrag.RoundedOffset(const Offset: TVec2): TVec2;

  // An arrow key's move stays level or upright
  function RoundedAxis(Way, AStart, AStep: double): double;
  begin
    if Way = 0 then
      Exit(0);
    Result := Round((AStart + Way) / AStep) * AStep - AStart;
  end;

begin
  Result := Offset;
  if FReference >= 0 then
  begin
    Result.X := RoundedAxis(Offset.X, FReferenceStart.X, FReferenceStep.X);
    Result.Y := RoundedAxis(Offset.Y, FReferenceStart.Y, FReferenceStep.Y);
  end;
  if FBlockedX then
    Result.X := 0;
  if FBlockedY then
    Result.Y := 0;
end;

function TSelectionDrag.MoveTo(const Offset: TVec2; out Reason: string): boolean;
var
  Node: TEvalNode;
  Index: integer;
  Rounded, Way: TVec2;
begin
  Reason := '';
  if FSingle then
  begin
    Node := FPattern.FindNode(FItems[0].Key);
    if Node is TNoteObject then
      Exit(DragNote(FPattern, TNoteObject(Node), FItems[0].Start + Offset, Reason, FKeepFormulas));
    Exit(DragPoint(FPattern, TPointObject(Node), FItems[0].Start + Offset, Reason, FKeepFormulas));
  end;
  Rounded := RoundedOffset(Offset);
  for Index := 0 to High(FItems) do
  begin
    if not FItems[Index].Moves then
      Continue;
    Way := Remaining(Index, Rounded);
    if (Way.Length > DEFAULT_TOLERANCE) and not MoveItem(Index, Way, Reason) then
      Exit(False);
  end;
  // The caller evaluates
  FStale := False;
  Result := True;
end;

function TSelectionDrag.Guide: TFieldGuide;
var
  Node: TEvalNode;
begin
  Result := Default(TFieldGuide);
  if FSingle then
  begin
    Node := FPattern.FindNode(FItems[0].Key);
    if not FKeepFormulas and (Node is TPointObject) and (PartialDragField(TPointObject(Node)) <> '') then
      Result := FieldGuide(FPattern, TPointObject(Node), PartialDragField(TPointObject(Node)));
    Exit;
  end;
  if (FReference < 0) or (FBlockedX = FBlockedY) then
    Exit;
  Result.Kind := fgLine;
  Result.Start := ItemAt(FReference);
  Result.Finish := Result.Start + Vec2(0, 1);
  if FBlockedY then
    Result.Finish := Result.Start + Vec2(1, 0);
end;

end.
