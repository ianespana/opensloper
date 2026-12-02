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

// The text the web apps show (issue #156), which the engine gives them by
// name (editor_strings). The linker leaves out a resourcestring no code
// reads, so WebText reads each one the web names: a string added to
// strings.ts is added here too, and web/tests/strings.test.ts names any
// that is missing.
unit Sloper.API.WebText;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils;

// Every resourcestring the web apps show, in the order web/src/ui/strings.ts
// names them; reading them here keeps them in the engine, which the linker
// would otherwise leave out where no other code reads them
function WebText: TStringArray;

implementation

uses
  Sloper.API.LayoutServer, Sloper.Core.IconSet, Sloper.Core.OutputProfiles, Sloper.Core.Shortcuts,
  Sloper.Core.SvgImport, Sloper.Document.MeasurementDocument, Sloper.Editor.DeleteChoice, Sloper.Editor.MaterialList,
  Sloper.Editor.ObjectList, Sloper.Editor.PropertyRows, Sloper.Editor.SelectionEdits, Sloper.Editor.ToolEdits,
  Sloper.Output.DraftPNG, Sloper.Output.LayoutDocument;

function WebText: TStringArray;
begin
  Result := [
    Sloper.Core.IconSet.rsIconOpen, Sloper.Core.IconSet.rsIconOpenSet, Sloper.Core.IconSet.rsIconNewSet,
    Sloper.Core.IconSet.rsIconEditSet, Sloper.Core.IconSet.rsIconSave, Sloper.Core.SvgImport.rsSvgTooLarge,
    Sloper.Core.IconSet.rsIconPrint, Sloper.Core.IconSet.rsIconUndo, Sloper.Core.IconSet.rsIconRedo,
    Sloper.Editor.SelectionEdits.rsSelectionDelete, Sloper.Core.IconSet.rsIconCopy,
    Sloper.Editor.SelectionEdits.rsSelectionPaste, Sloper.Editor.DeleteChoice.rsDeleteAll,
    Sloper.Editor.DeleteChoice.rsDeleteDetach, Sloper.Editor.DeleteChoice.rsDeleteCancel,
    Sloper.Core.IconSet.rsIconPublish, Sloper.Core.Shortcuts.rsKeyFit, Sloper.Core.IconSet.rsIconTrueSize,
    Sloper.Core.IconSet.rsIconRulers, Sloper.Core.IconSet.rsIconDependents, Sloper.Core.IconSet.rsIconPieceFills,
    Sloper.Core.IconSet.rsIconPieceFillsText, Sloper.Core.IconSet.rsIconAnnotations,
    Sloper.Core.IconSet.rsIconAnnotationsText, Sloper.Core.IconSet.rsIconMenuPieces,
    Sloper.Core.IconSet.rsIconSelectNext, Sloper.Core.IconSet.rsIconSelectPrevious,
    Sloper.Core.IconSet.rsIconTabProperties, Sloper.Core.IconSet.rsIconTabObjects,
    Sloper.Core.IconSet.rsIconTabVariables, Sloper.Core.IconSet.rsIconTabMeasurements,
    Sloper.Core.IconSet.rsIconTabFeatures, Sloper.Core.IconSet.rsIconTabMaterials,
    Sloper.Core.IconSet.rsIconTabGarment, Sloper.Core.IconSet.rsIconProblems, Sloper.Core.IconSet.rsIconExport,
    Sloper.Output.DraftPNG.rsPngWidth, Sloper.Editor.MaterialList.rsMaterialColour,
    Sloper.Editor.MaterialList.rsMaterialName, Sloper.Editor.MaterialList.rsMaterialFill,
    Sloper.Editor.MaterialList.rsMaterialAllowance, Sloper.Editor.MaterialList.rsMaterialSize,
    Sloper.Core.IconSet.rsIconNew, Sloper.Editor.PropertyRows.rsPropName,
    Sloper.Editor.SelectionEdits.rsSelectionGroupPoints, Sloper.Core.IconSet.rsIconTabNotes,
    Sloper.Editor.ObjectList.rsFieldFormula, Sloper.Core.IconSet.rsIconImport, Sloper.Core.IconSet.rsIconFitPages,
    Sloper.Core.IconSet.rsIconZoomIn, Sloper.Core.IconSet.rsIconZoomOut, Sloper.Core.IconSet.rsIconUndoText,
    Sloper.Core.IconSet.rsIconRedoText, Sloper.Core.IconSet.rsIconZoomArea, Sloper.Core.IconSet.rsIconTabPatterns,
    Sloper.Output.LayoutDocument.rsLayoutRemovePattern, Sloper.Core.IconSet.rsIconTabInfo,
    Sloper.Editor.ToolEdits.rsToolAddNote, Sloper.Editor.PropertyRows.rsPropNoteAlign,
    Sloper.Editor.PropertyRows.rsPropNoteAlignLeft, Sloper.Editor.PropertyRows.rsPropNoteAlignCentre,
    Sloper.Editor.PropertyRows.rsPropNoteAlignRight, Sloper.Editor.PropertyRows.rsPropNoteBoxCaption,
    Sloper.Editor.PropertyRows.rsPropNoteFont, Sloper.Editor.PropertyRows.rsPropFontDefault,
    Sloper.Editor.PropertyRows.rsPropNoteBold, Sloper.Editor.PropertyRows.rsPropNoteItalic,
    Sloper.Output.LayoutDocument.rsLayoutDeleteNote, Sloper.Core.IconSet.rsIconTabOutput,
    Sloper.Editor.MaterialList.rsMaterialFillHatch, Sloper.Core.OutputProfiles.rsOutputProfileAll,
    Sloper.Editor.PropertyRows.rsPropFlip, Sloper.Output.LayoutDocument.rsLayoutCannotPlace,
    Sloper.API.LayoutServer.rsLayoutChangePack, Sloper.Core.IconSet.rsIconCheck, Sloper.Core.IconSet.rsIconCheckText,
    Sloper.Core.IconSet.rsIconStopCheck, Sloper.Core.IconSet.rsIconStopCheckText,
    Sloper.Document.MeasurementDocument.rsChangeDeleteSize];
end;

end.
