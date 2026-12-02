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
  Sloper.Core.SvgImport, Sloper.Document.MeasurementDocument, Sloper.Editor.Captions, Sloper.Editor.DeleteChoice,
  Sloper.Editor.MaterialList, Sloper.Editor.ObjectList, Sloper.Editor.PropertyRows, Sloper.Editor.SelectionEdits,
  Sloper.Editor.SuggestionGrade, Sloper.Editor.ToolEdits, Sloper.Output.DraftPNG, Sloper.Output.LayoutDocument;

function WebText: TStringArray;
begin
  Result := [
    Sloper.Editor.Captions.rsUntitled, Sloper.Core.IconSet.rsIconOpen, Sloper.Core.IconSet.rsIconOpenSet,
    Sloper.Core.IconSet.rsIconNewSet, Sloper.Core.IconSet.rsIconEditSet, Sloper.Core.IconSet.rsIconSave,
    Sloper.Core.SvgImport.rsSvgTooLarge, Sloper.Core.IconSet.rsIconPrint, Sloper.Editor.Captions.rsPrintTitle,
    Sloper.Editor.Captions.rsPaper, Sloper.Core.IconSet.rsIconUndo, Sloper.Core.IconSet.rsIconRedo,
    Sloper.Editor.SelectionEdits.rsSelectionDelete, Sloper.Core.IconSet.rsIconCopy,
    Sloper.Editor.SelectionEdits.rsSelectionPaste, Sloper.Editor.DeleteChoice.rsDeleteAll,
    Sloper.Editor.DeleteChoice.rsDeleteDetach, Sloper.Editor.DeleteChoice.rsDeleteCancel,
    Sloper.Core.IconSet.rsIconPublish, Sloper.Core.Shortcuts.rsKeyFit, Sloper.Core.IconSet.rsIconTrueSize,
    Sloper.Core.IconSet.rsIconRulers, Sloper.Core.IconSet.rsIconDependents, Sloper.Core.IconSet.rsIconPieceFills,
    Sloper.Core.IconSet.rsIconPieceFillsText, Sloper.Core.IconSet.rsIconAnnotations,
    Sloper.Core.IconSet.rsIconAnnotationsText, Sloper.Core.IconSet.rsIconMenuPieces,
    Sloper.Editor.Captions.rsDrawRoleHint, Sloper.Core.IconSet.rsIconSelectNext,
    Sloper.Core.IconSet.rsIconSelectPrevious, Sloper.Core.IconSet.rsIconTabProperties,
    Sloper.Core.IconSet.rsIconTabObjects, Sloper.Core.IconSet.rsIconTabVariables,
    Sloper.Core.IconSet.rsIconTabMeasurements, Sloper.Core.IconSet.rsIconTabFeatures,
    Sloper.Core.IconSet.rsIconTabMaterials, Sloper.Core.IconSet.rsIconTabGarment, Sloper.Core.IconSet.rsIconProblems,
    Sloper.Editor.Captions.rsProblemsNone, Sloper.Editor.Captions.rsGarmentAllMaterials,
    Sloper.Editor.Captions.rsGarmentMaterialHint, Sloper.Editor.Captions.rsGarmentFollow,
    Sloper.Editor.Captions.rsGarmentFollowHint, Sloper.Core.IconSet.rsIconExport, Sloper.Output.DraftPNG.rsPngWidth,
    Sloper.Editor.Captions.rsGarmentNoPieces, Sloper.Editor.Captions.rsGarmentNoPiecesOfMaterial,
    Sloper.Editor.MaterialList.rsMaterialColour, Sloper.Editor.MaterialList.rsMaterialName,
    Sloper.Editor.MaterialList.rsMaterialFill, Sloper.Editor.MaterialList.rsMaterialAllowance,
    Sloper.Editor.MaterialList.rsMaterialSize, Sloper.Editor.Captions.rsMaterialEditHint,
    Sloper.Core.IconSet.rsIconNew, Sloper.Editor.Captions.rsMaterialsNewHint,
    Sloper.Editor.Captions.rsMaterialsDeleteHint, Sloper.Editor.PropertyRows.rsPropName,
    Sloper.Editor.Captions.rsMaterialsAllowanceHint, Sloper.Editor.Captions.rsMaterialsWidthHint,
    Sloper.Editor.Captions.rsMaterialsLengthHint, Sloper.Editor.Captions.rsMaterialsTurnsHint,
    Sloper.Editor.Captions.rsMaterialsFabricHint, Sloper.Editor.Captions.rsMaterialsClose,
    Sloper.Editor.Captions.rsListSearch, Sloper.Editor.Captions.rsObjectsAll,
    Sloper.Editor.SelectionEdits.rsSelectionGroupPoints, Sloper.Editor.Captions.rsObjectsEdges,
    Sloper.Core.IconSet.rsIconTabNotes, Sloper.Editor.Captions.rsColumnOperation,
    Sloper.Editor.Captions.rsColumnValue, Sloper.Editor.Captions.rsColumnState,
    Sloper.Editor.Captions.rsColumnFormulas, Sloper.Editor.ObjectList.rsFieldFormula,
    Sloper.Editor.Captions.rsColumnDescription, Sloper.Core.IconSet.rsIconImport,
    Sloper.Editor.Captions.rsVariablesImportHint, Sloper.Editor.Captions.rsMeasurementsKey,
    Sloper.Editor.Captions.rsMeasurementsValue, Sloper.Editor.Captions.rsMeasurementsMissing,
    Sloper.Editor.Captions.rsMeasurementsNoSet, Sloper.Editor.Captions.rsMeasurementsSize,
    Sloper.Editor.Captions.rsMeasurementsRevertHint, Sloper.Editor.Captions.rsMeasurementsTestHint,
    Sloper.Editor.Captions.rsMeasurementsTestOff, Sloper.Editor.Captions.rsMeasurementsTestPaused,
    Sloper.Editor.Captions.rsPropSuggestHint, Sloper.Editor.SuggestionGrade.rsGradeNoValue,
    Sloper.Editor.Captions.rsPublishTitle, Sloper.Editor.Captions.rsNoProblems, Sloper.Editor.Captions.rsProblemsHint,
    Sloper.Editor.Captions.rsPreviewCover, Sloper.Core.IconSet.rsIconFitPages, Sloper.Core.IconSet.rsIconZoomIn,
    Sloper.Core.IconSet.rsIconZoomOut, Sloper.Core.IconSet.rsIconUndoText, Sloper.Core.IconSet.rsIconRedoText,
    Sloper.Core.IconSet.rsIconZoomArea, Sloper.Editor.Captions.rsPreviewZoomAreaHint,
    Sloper.Core.IconSet.rsIconTabPatterns, Sloper.Editor.Captions.rsPatternsLabel,
    Sloper.Output.LayoutDocument.rsLayoutRemovePattern, Sloper.Editor.Captions.rsPatternSet,
    Sloper.Editor.Captions.rsSourceSize, Sloper.Editor.Captions.rsNeedSize, Sloper.Editor.Captions.rsNeedNeeded,
    Sloper.Editor.Captions.rsNeedNothing, Sloper.Core.IconSet.rsIconTabInfo, Sloper.Editor.Captions.rsShowTitleBlock,
    Sloper.Editor.Captions.rsEveryPage, Sloper.Editor.Captions.rsCorner, Sloper.Editor.Captions.rsCornerBottomRight,
    Sloper.Editor.Captions.rsCornerBottomLeft, Sloper.Editor.Captions.rsCornerTopRight,
    Sloper.Editor.Captions.rsFieldPattern, Sloper.Editor.Captions.rsFieldLayout, Sloper.Editor.Captions.rsFieldDate,
    Sloper.Editor.Captions.rsFieldCutList, Sloper.Editor.Captions.rsFieldMaterialNeeded,
    Sloper.Editor.ToolEdits.rsToolAddNote, Sloper.Editor.Captions.rsChooseNote, Sloper.Editor.Captions.rsSheetNote,
    Sloper.Editor.Captions.rsNoteSize, Sloper.Editor.PropertyRows.rsPropNoteAlign,
    Sloper.Editor.PropertyRows.rsPropNoteAlignLeft, Sloper.Editor.PropertyRows.rsPropNoteAlignCentre,
    Sloper.Editor.PropertyRows.rsPropNoteAlignRight, Sloper.Editor.PropertyRows.rsPropNoteBoxCaption,
    Sloper.Editor.PropertyRows.rsPropNoteFont, Sloper.Editor.PropertyRows.rsPropFontDefault,
    Sloper.Editor.PropertyRows.rsPropNoteBold, Sloper.Editor.PropertyRows.rsPropNoteItalic,
    Sloper.Output.LayoutDocument.rsLayoutDeleteNote, Sloper.Core.IconSet.rsIconTabOutput,
    Sloper.Editor.Captions.rsOutputTiled, Sloper.Editor.Captions.rsOutputLarge,
    Sloper.Editor.Captions.rsOutputProjector, Sloper.Editor.Captions.rsOutputMaterial,
    Sloper.Editor.Captions.rsRollWidth, Sloper.Editor.Captions.rsMaterialWidth,
    Sloper.Editor.Captions.rsMaterialLength, Sloper.Editor.Captions.rsAllowTurns,
    Sloper.Editor.Captions.rsPaperCustom, Sloper.Editor.Captions.rsPaperWidth, Sloper.Editor.Captions.rsPaperHeight,
    Sloper.Editor.Captions.rsMargin, Sloper.Editor.Captions.rsOverlap, Sloper.Editor.Captions.rsMarks,
    Sloper.Editor.Captions.rsMarksDiamond, Sloper.Editor.Captions.rsMarksHalfCircle, Sloper.Editor.Captions.rsContent,
    Sloper.Editor.Captions.rsFill, Sloper.Editor.Captions.rsFillTint, Sloper.Editor.MaterialList.rsMaterialFillHatch,
    Sloper.Editor.Captions.rsOutputProfile, Sloper.Core.OutputProfiles.rsOutputProfileAll,
    Sloper.Editor.Captions.rsMaterialLimit, Sloper.Editor.Captions.rsMaterialAll,
    Sloper.Editor.Captions.rsExportGroup, Sloper.Editor.Captions.rsSelectedPiece, Sloper.Editor.Captions.rsTurn,
    Sloper.Editor.PropertyRows.rsPropFlip, Sloper.Editor.Captions.rsRemove, Sloper.Editor.Captions.rsArrange,
    Sloper.Editor.Captions.rsTrayGroup, Sloper.Editor.Captions.rsTray, Sloper.Editor.Captions.rsTrayEmpty,
    Sloper.Editor.Captions.rsTrayNoPieces, Sloper.Output.LayoutDocument.rsLayoutCannotPlace,
    Sloper.Editor.Captions.rsPlaceNew, Sloper.API.LayoutServer.rsLayoutChangePack,
    Sloper.Editor.Captions.rsMeasurementsTitle, Sloper.Editor.Captions.rsShowIn, Sloper.Editor.Captions.rsColumnKey,
    Sloper.Editor.Captions.rsAdd, Sloper.Editor.Captions.rsUp, Sloper.Editor.Captions.rsDown,
    Sloper.Editor.Captions.rsCatalogueTitle, Sloper.Editor.Captions.rsAllGroups, Sloper.Editor.Captions.rsAddKnown,
    Sloper.Core.IconSet.rsIconCheck, Sloper.Core.IconSet.rsIconCheckText, Sloper.Core.IconSet.rsIconStopCheck,
    Sloper.Core.IconSet.rsIconStopCheckText, Sloper.Editor.Captions.rsMissingTitle,
    Sloper.Editor.Captions.rsMissingFix, Sloper.Document.MeasurementDocument.rsChangeDeleteSize,
    Sloper.Editor.Captions.rsSizeLeft, Sloper.Editor.Captions.rsSizeRight, Sloper.Editor.Captions.rsSizePrompt,
    Sloper.Editor.Captions.rsImportNotes, Sloper.Editor.Captions.rsImportCorrected,
    Sloper.Editor.Captions.rsImportKept, Sloper.Editor.Captions.rsImportTranslated, Sloper.Editor.Captions.rsClose];
end;

end.
