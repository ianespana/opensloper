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

// Placing a Rotate, Mirror or Move Copy on the canvas (#49), with a ghost of
// the copies following the pointer:
// - Rotate: click the pivot, then where to turn to. The copies turn so the
//   sources' centre faces the pointer. The turn snaps so a copied point lands
//   on the line from the pivot to another point, or a copied straight edge
//   lies along another; else to whole degrees, or 15 with Coarse.
// - Move: click a base point, then where it goes; a point there gives
//   formulas that follow both. A second click on the base puts the copies
//   beside the sources.
// - Mirror: click a straight edge, or two points.
// The gesture so far is a TTransformPlace the canvas keeps; nothing changes
// until the last click, one undo step. Both editors' canvases use these. No
// LCL dependency.
unit Sloper.Editor.TransformPlace;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Sloper.Core.Geometry, Sloper.Core.Draft, Sloper.Core.Transform, Sloper.Core.Pattern, Sloper.Document.PatternDocument,
  Sloper.Editor.SelectionEdits;

type
  TVec2Lines = array of TVec2Array;

  // What has been picked so far
  TTransformPlace = record
    Kind: TTransformKind;
    Sources: TStringArray;
    // Rotate: the pivot; Mirror: the axis's first point; '' until picked
    PointKey: string;
    // Move: whether the base is picked, where, and the point it snapped to
    HasBase: boolean;
    Base: TVec2;
    BaseKey: string;
  end;

  // What the pointer would do where it is
  TTransformAim = record
    // A click there makes the copies Spec describes
    Ready: boolean;
    Spec: TTransformSpec;
    // The copies as they would be, in mm: edges as polylines, and points
    Lines: TVec2Lines;
    Points: TVec2Array;
    // Where the pointer snapped, to mark it
    HasMark: boolean;
    Mark: TVec2;
    // The objects the gesture is working with, to label
    Keys: TStringArray;
    // For the status bar: what to click, or the value a click gives
    Message: string;
  end;

  // What a click did
  TTransformClickResult = (tcPicked, tcMade, tcMissed);

const
  // As the editor methods name them
  TRANSFORM_KIND_NAMES: array[TTransformKind] of string = ('rotate', 'mirror', 'move');

function StartTransformPlace(Kind: TTransformKind; const Sources: TStringArray): TTransformPlace;
// The aim at At, Radius mm being how near counts. NoSnap turns snapping off;
// Coarse turns in steps of 15 degrees.
function TransformAim(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean): TTransformAim;
// A click at At: picks the next thing (tcPicked), makes the copies as one
// undo step (tcMade, Edit saying how it went, the gesture over), or finds
// nothing to pick (tcMissed, Message saying what to click)
function TransformClick(Document: TPatternDocument; var Place: TTransformPlace; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean; out Edit: TSelectionEdit; out Message: string): TTransformClickResult;
// What to click first, for the status bar
function TransformStartMessage(Kind: TTransformKind): string;

resourcestring
  rsPlacePickPivot = 'Rotate Copy: click the point to turn about; Escape cancels';
  rsPlaceTurn = 'Rotate Copy: %s°; click to place; Escape cancels';
  rsPlaceTurnOnto = 'Rotate Copy: %s°, %s on the line to %s; click to place';
  rsPlaceTurnAlong = 'Rotate Copy: %s°, %s along %s; click to place';
  rsPlacePickBase = 'Move Copy: click the point to move from; Escape cancels';
  rsPlaceMove = 'Move Copy: %s across, %s down; click to place; Escape cancels';
  rsPlaceMoveOnto = 'Move Copy: %s onto %s; click to place';
  rsPlaceMoveAside = 'Move Copy: click here again to put the copies beside, or move to place them';
  rsPlacePickAxis = 'Mirror Copy: click a straight edge, or the first of two points; Escape cancels';
  rsPlaceMirrorIn = 'Mirror Copy: in %s; click to place';
  rsPlacePickSecond = 'Mirror Copy: click the second point; Escape cancels';
  rsPlaceNotAPoint = 'Click a point';
  rsPlaceNotAnAxis = 'Click a straight edge or a point';

implementation

uses
  Math, StrUtils, Sloper.Core.Bounds, Sloper.Core.Drag, Sloper.Core.Evaluator, Sloper.Core.Names, Sloper.Core.Units,
  Sloper.Editor.Scene,
  Sloper.Editor.Snap;

const
  // How finely the ghost's curves are drawn (mm)
  GHOST_TOLERANCE = 0.1;
  // A turn snaps in these steps when nothing else is near (degrees)
  FINE_TURN_STEP = 1;
  COARSE_TURN_STEP = 15;
  FREE_TURN_DECIMALS = 1;
  // Nearer than this to the pivot the pointer gives no direction (mm)
  MIN_TURN_REACH = 1E-6;
  // Turns nearer than this are the same (degrees)
  TIE_MARGIN = 1E-6;

type
  TTurnSnap = record
    Found: boolean;
    Angle, Gap: double;
    Moved, Target: string;
    OnLine: boolean;
    At: TVec2;
  end;

// A number written as formula text, with a point for its decimals
function TextValue(const Text: string): double;
var
  Formats: TFormatSettings;
begin
  Formats := DefaultFormatSettings;
  Formats.DecimalSeparator := '.';
  Result := StrToFloat(Text, Formats);
end;

function StartTransformPlace(Kind: TTransformKind; const Sources: TStringArray): TTransformPlace;
begin
  Result := Default(TTransformPlace);
  Result.Kind := Kind;
  Result.Sources := Copy(Sources);
end;

function TransformStartMessage(Kind: TTransformKind): string;
begin
  case Kind of
    tkRotate: Result := rsPlacePickPivot;
    tkMirror: Result := rsPlacePickAxis;
    else
      Result := rsPlacePickBase;
  end;
end;

function PointPlace(Pattern: TPattern; const Key: string; out At: TVec2): boolean;
var
  Node: TEvalNode;
begin
  Node := Pattern.FindNode(Key);
  Result := (Node is TPointObject) and Node.HasResult;
  if Result then
    At := TPointObject(Node).Position
  else
    At := Vec2(0, 0);
end;

// The sources' points, their edges' ends among them, and their edges
procedure SourceParts(Pattern: TPattern; const Sources: TStringArray; out Points, Edges: TStringArray);
var
  Key: string;
  Node: TEvalNode;

  procedure AddOnce(var List: TStringArray; const AKey: string);
  begin
    if IndexStr(AKey, List) < 0 then
      Insert(AKey, List, Length(List));
  end;

begin
  Points := nil;
  Edges := nil;
  for Key in Sources do
  begin
    Node := Pattern.FindNode(Key);
    if Node is TPointObject then
      AddOnce(Points, Key)
    else if Node is TEdgeObject then
    begin
      AddOnce(Edges, Key);
      AddOnce(Points, TEdgeObject(Node).StartKey);
      AddOnce(Points, TEdgeObject(Node).EndKey);
    end;
  end;
end;

// The copies Map would make
procedure GhostOf(Pattern: TPattern; const Sources: TStringArray; const Map: TAffine2; var Aim: TTransformAim);
var
  Points, Edges: TStringArray;
  Key: string;
  Line: TVec2Array;
  Index: integer;
  At: TVec2;
  Node: TEvalNode;
begin
  SourceParts(Pattern, Sources, Points, Edges);
  for Key in Points do
    if PointPlace(Pattern, Key, At) then
      Insert(Map.Apply(At), Aim.Points, Length(Aim.Points));
  for Key in Edges do
  begin
    Node := Pattern.FindNode(Key);
    if not Node.HasResult then
      Continue;
    Line := EdgePolyline(TEdgeObject(Node), GHOST_TOLERANCE);
    for Index := 0 to High(Line) do
      Line[Index] := Map.Apply(Line[Index]);
    Insert(Line, Aim.Lines, Length(Aim.Lines));
  end;
end;

// Degrees from First to Second, from -180 up to 180
function TurnBetween(First, Second: double): double;
begin
  Result := NormalizeAngle(Second - First);
  if Result > 180 then
    Result := Result - 360;
end;

function NameIsPlain(Pattern: TPattern; const Key: string): boolean;
var
  Node: TEvalNode;
begin
  Node := Pattern.FindNode(Key);
  Result := (Node is TDraftObject) and IsValidName(TDraftObject(Node).Name);
end;

function DisplayNameOf(Pattern: TPattern; const Key: string): string;
begin
  Result := Pattern.FindNode(Key).DisplayName;
end;

// The turn nearest Raw, within Reach degrees, that puts a copied point on the
// line from the pivot to another point, or a copied straight edge along
// another straight edge
function SnapTurn(Pattern: TPattern; const Place: TTransformPlace; const Pivot: TVec2; Raw, Reach: double): TTurnSnap;
var
  Points, Edges: TStringArray;
  Key: string;
  Index: integer;
  Moved, Other: TEvalNode;
  From, Onto: TVec2;
  Candidate, Gap, Turn: double;
  Half: integer;

  procedure Consider(ACandidate: double; const AMoved, ATarget: string; AOnLine: boolean; const AAt: TVec2);
  begin
    Gap := Abs(TurnBetween(Raw, ACandidate));
    // A tie goes to what came first: a point before an edge
    if (Gap <= Reach) and (not Result.Found or (Gap < Result.Gap - TIE_MARGIN)) then
    begin
      Result.Found := True;
      Result.Gap := Gap;
      Result.Angle := TurnBetween(0, ACandidate);
      Result.Moved := AMoved;
      Result.Target := ATarget;
      Result.OnLine := AOnLine;
      Result.At := AAt;
    end;
  end;

begin
  Result := Default(TTurnSnap);
  SourceParts(Pattern, Place.Sources, Points, Edges);
  for Key in Points do
  begin
    if (Key = Place.PointKey) or not PointPlace(Pattern, Key, From) or PointsNear(From, Pivot) then
      Continue;
    for Index := 0 to Pattern.ObjectCount - 1 do
    begin
      Other := Pattern.Objects[Index];
      if not (Other is TPointObject) or not Other.HasResult or (Other.Key = Place.PointKey) or (IndexStr(Other.Key, Points) >= 0) or
        not Pattern.IsActive(TDraftObject(Other)) then
        Continue;
      Onto := TPointObject(Other).Position;
      if PointsNear(Onto, Pivot) then
        Continue;
      Candidate := AngleBetween(Pivot, Onto) - AngleBetween(Pivot, From);
      Consider(Candidate, Key, Other.Key, True, Onto);
    end;
  end;
  for Key in Edges do
  begin
    Moved := Pattern.FindNode(Key);
    if not TEdgeObject(Moved).IsStraight or not Moved.HasResult or (TEdgeObject(Moved).Length <= 0) then
      Continue;
    Turn := AngleBetween(TEdgeObject(Moved).PointAtLength(0), TEdgeObject(Moved).PointAtLength(TEdgeObject(Moved).Length));
    for Index := 0 to Pattern.ObjectCount - 1 do
    begin
      Other := Pattern.Objects[Index];
      if not (Other is TEdgeObject) or (IndexStr(Other.Key, Edges) >= 0) or not TEdgeObject(Other).IsStraight or not
        Other.HasResult or (TEdgeObject(Other).Length <= 0) or not Pattern.IsActive(TDraftObject(Other)) then
        Continue;
      for Half := 0 to 1 do
        Consider(AngleBetween(TEdgeObject(Other).PointAtLength(0), TEdgeObject(Other).PointAtLength(TEdgeObject(Other).Length)) +
          180 * Half - Turn, Key, Other.Key, False, TEdgeObject(Other).PointAtLength(TEdgeObject(Other).Length / 2));
    end;
  end;
end;

procedure AimRotate(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double; NoSnap, Coarse: boolean;
  var Aim: TTransformAim);
var
  Pivot, Centre: TVec2;
  Bounds: TRect2;
  Raw, Angle, Reach, Step: double;
  Snap: TTurnSnap;
  AngleText: string;
  Point: TPointObject;
begin
  if Place.PointKey = '' then
  begin
    Aim.Message := rsPlacePickPivot;
    Point := PointAt(Pattern, At, Radius);
    if Assigned(Point) then
    begin
      Aim.HasMark := True;
      Aim.Mark := Point.Position;
    end;
    Exit;
  end;
  if not PointPlace(Pattern, Place.PointKey, Pivot) then
    Exit;
  Aim.Keys := [Place.PointKey];
  Centre := Pivot;
  if ObjectsBounds(Pattern, Place.Sources, Bounds) then
    Centre := Vec2((Bounds.MinX + Bounds.MaxX) / 2, (Bounds.MinY + Bounds.MaxY) / 2);
  Raw := 0;
  if Distance(Pivot, At) > MIN_TURN_REACH then
  begin
    Raw := AngleBetween(Pivot, At);
    if not PointsNear(Pivot, Centre) then
      Raw := Raw - AngleBetween(Pivot, Centre);
  end;
  Raw := TurnBetween(0, Raw);
  Snap := Default(TTurnSnap);
  if not NoSnap and (Distance(Pivot, At) > Radius) then
  begin
    Reach := RadToDeg(Radius / Distance(Pivot, At));
    Snap := SnapTurn(Pattern, Place, Pivot, Raw, Reach);
  end;
  if Snap.Found then
    Angle := Snap.Angle
  else if NoSnap then
    Angle := Raw
  else
  begin
    Step := FINE_TURN_STEP;
    if Coarse then
      Step := COARSE_TURN_STEP;
    Angle := Round(Raw / Step) * Step;
  end;
  AngleText := RoundedText(Angle, DRAG_ANGLE_DECIMALS);
  if NoSnap then
    AngleText := RoundedText(Angle, FREE_TURN_DECIMALS);
  Aim.Spec.Kind := tkRotate;
  Aim.Spec.Sources := Place.Sources;
  Aim.Spec.Pivot := Place.PointKey;
  Aim.Spec.Angle := AngleText;
  Aim.Ready := True;
  GhostOf(Pattern, Place.Sources, AffineTurnAbout(Pivot, TextValue(AngleText)), Aim);
  if Snap.Found then
  begin
    Aim.HasMark := True;
    Aim.Mark := Snap.At;
    Insert([Snap.Moved, Snap.Target], Aim.Keys, Length(Aim.Keys));
    if Snap.OnLine then
      Aim.Message := Format(rsPlaceTurnOnto, [AngleText, DisplayNameOf(Pattern, Snap.Moved), DisplayNameOf(Pattern, Snap.Target)])
    else
      Aim.Message := Format(rsPlaceTurnAlong, [AngleText, DisplayNameOf(Pattern, Snap.Moved), DisplayNameOf(Pattern, Snap.Target)]);
  end
  else
    Aim.Message := Format(rsPlaceTurn, [AngleText]);
end;

// Where the pointer goes for Move: a point, an edge or a crossing near it
function MoveSnap(Pattern: TPattern; const At: TVec2; Radius: double; NoSnap: boolean): TSnap;
begin
  if NoSnap then
  begin
    Result := Default(TSnap);
    Result.Position := At;
  end
  else
    Result := FindSnap(Pattern, At, Radius);
end;

procedure AimMove(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double; NoSnap: boolean;
  var Aim: TTransformAim);
var
  Snap: TSnap;
  Offset: TVec2;
begin
  Snap := MoveSnap(Pattern, At, Radius, NoSnap);
  if Snap.Kind <> snFree then
  begin
    Aim.HasMark := True;
    Aim.Mark := Snap.Position;
  end;
  if not Place.HasBase then
  begin
    Aim.Message := rsPlacePickBase;
    if Snap.Kind = snPoint then
      Aim.Keys := [Snap.PointKey];
    Exit;
  end;
  Aim.Spec.Kind := tkMove;
  Aim.Spec.Sources := Place.Sources;
  Aim.Ready := True;
  if Place.BaseKey <> '' then
    Aim.Keys := [Place.BaseKey];
  if Distance(At, Place.Base) <= Radius then
  begin
    // Beside the sources, as Move Copy put them before #49
    Aim.Spec.DX := MoveAsideText(Pattern, Place.Sources);
    Aim.Spec.DY := '0';
    Aim.Message := rsPlaceMoveAside;
    Aim.HasMark := False;
    Offset := Vec2(TextValue(Aim.Spec.DX) * MILLIMETRES_PER_UNIT[Pattern.Units], 0);
  end
  else
  begin
    Offset := Snap.Position - Place.Base;
    if (Snap.Kind = snPoint) and (Place.BaseKey <> '') and (Snap.PointKey <> Place.BaseKey) and
      NameIsPlain(Pattern, Snap.PointKey) and NameIsPlain(Pattern, Place.BaseKey) then
    begin
      // They follow the two points
      Aim.Spec.DX := Format('%s.x - %s.x', [DisplayNameOf(Pattern, Snap.PointKey), DisplayNameOf(Pattern, Place.BaseKey)]);
      Aim.Spec.DY := Format('%s.y - %s.y', [DisplayNameOf(Pattern, Snap.PointKey), DisplayNameOf(Pattern, Place.BaseKey)]);
      Insert(Snap.PointKey, Aim.Keys, Length(Aim.Keys));
      Aim.Message := Format(rsPlaceMoveOnto, [DisplayNameOf(Pattern, Place.BaseKey), DisplayNameOf(Pattern, Snap.PointKey)]);
    end
    else
    begin
      Aim.Spec.DX := RoundLengthFormulaText(Offset.X, Pattern.Units);
      Aim.Spec.DY := RoundLengthFormulaText(Offset.Y, Pattern.Units);
      Offset := Vec2(TextValue(Aim.Spec.DX), TextValue(Aim.Spec.DY)) * MILLIMETRES_PER_UNIT[Pattern.Units];
      Aim.Message := Format(rsPlaceMove, [LengthWithUnit(Offset.X, Pattern.Units), LengthWithUnit(Offset.Y, Pattern.Units)]);
    end;
  end;
  GhostOf(Pattern, Place.Sources, AffineShift(Offset), Aim);
end;

// A straight edge to mirror in, near At
function AxisEdgeAt(Pattern: TPattern; const At: TVec2; Radius: double): TEdgeObject;
begin
  Result := EdgeAt(Pattern, At, Radius);
  if Assigned(Result) and (not Result.IsStraight or not Result.HasResult or (Result.Length <= 0)) then
    Result := nil;
end;

procedure AimMirror(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double; var Aim: TTransformAim);
var
  First, Second: TVec2;
  Point: TPointObject;
  Edge: TEdgeObject;
begin
  Point := PointAt(Pattern, At, Radius);
  if Assigned(Point) and (Point.Key = Place.PointKey) then
    Point := nil;
  Aim.Spec.Kind := tkMirror;
  Aim.Spec.Sources := Place.Sources;
  if Place.PointKey = '' then
  begin
    Aim.Message := rsPlacePickAxis;
    if Assigned(Point) then
    begin
      Aim.HasMark := True;
      Aim.Mark := Point.Position;
      Aim.Keys := [Point.Key];
      Exit;
    end;
    Edge := AxisEdgeAt(Pattern, At, Radius);
    if not Assigned(Edge) then
      Exit;
    Aim.Spec.AxisEdge := Edge.Key;
    Aim.Ready := True;
    Aim.Keys := [Edge.Key];
    Aim.Message := Format(rsPlaceMirrorIn, [Edge.DisplayName]);
    GhostOf(Pattern, Place.Sources, AffineReflect(Edge.PointAtLength(0), Edge.PointAtLength(Edge.Length)), Aim);
    Exit;
  end;
  if not PointPlace(Pattern, Place.PointKey, First) then
    Exit;
  Aim.Keys := [Place.PointKey];
  Aim.Message := rsPlacePickSecond;
  Second := At;
  if Assigned(Point) then
  begin
    Second := Point.Position;
    Aim.Spec.AxisA := Place.PointKey;
    Aim.Spec.AxisB := Point.Key;
    Aim.Ready := True;
    Aim.HasMark := True;
    Aim.Mark := Second;
    Insert(Point.Key, Aim.Keys, Length(Aim.Keys));
    Aim.Message := Format(rsPlaceMirrorIn, [DisplayNameOf(Pattern, Place.PointKey) + ', ' + Point.DisplayName]);
  end;
  if not PointsNear(First, Second) then
    GhostOf(Pattern, Place.Sources, AffineReflect(First, Second), Aim);
end;

function TransformAim(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean): TTransformAim;
begin
  Result := Default(TTransformAim);
  case Place.Kind of
    tkRotate: AimRotate(Pattern, Place, At, Radius, NoSnap, Coarse, Result);
    tkMirror: AimMirror(Pattern, Place, At, Radius, Result);
    else
      AimMove(Pattern, Place, At, Radius, NoSnap, Result);
  end;
end;

function TransformClick(Document: TPatternDocument; var Place: TTransformPlace; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean; out Edit: TSelectionEdit; out Message: string): TTransformClickResult;
var
  Pattern: TPattern;
  Aim: TTransformAim;
  Point: TPointObject;
  Snap: TSnap;
begin
  Edit := Default(TSelectionEdit);
  Pattern := Document.Pattern;
  Aim := TransformAim(Pattern, Place, At, Radius, NoSnap, Coarse);
  if Aim.Ready then
  begin
    Edit := AddTransform(Document, Aim.Spec);
    Message := Edit.Message;
    Exit(tcMade);
  end;
  Result := tcMissed;
  Message := Aim.Message;
  case Place.Kind of
    tkRotate, tkMirror:
    begin
      Point := PointAt(Pattern, At, Radius);
      if Assigned(Point) and (Point.Key <> Place.PointKey) and (Place.PointKey = '') then
      begin
        Place.PointKey := Point.Key;
        Message := TransformAim(Pattern, Place, Point.Position, Radius, NoSnap, Coarse).Message;
        Exit(tcPicked);
      end;
      if Place.Kind = tkRotate then
        Message := rsPlaceNotAPoint
      else if Place.PointKey = '' then
        Message := rsPlaceNotAnAxis
      else
        Message := rsPlaceNotAPoint;
    end;
    tkMove:
    begin
      Snap := MoveSnap(Pattern, At, Radius, NoSnap);
      Place.HasBase := True;
      Place.Base := Snap.Position;
      Place.BaseKey := '';
      if Snap.Kind = snPoint then
        Place.BaseKey := Snap.PointKey;
      Message := TransformAim(Pattern, Place, At, Radius, NoSnap, Coarse).Message;
      Result := tcPicked;
    end;
  end;
end;

end.
