/// Every user-facing string in the app.
///
/// A constructor with required named parameters means a string cannot be added
/// to English without the compiler demanding it in every language: missing
/// translations are a build error, not something to catch in review.
class AppStrings {
  const AppStrings({
    required this.tagline,
    required this.language,
    required this.switchToDark,
    required this.switchToLight,
    required this.welcomeBack,
    required this.signInSubtitle,
    required this.email,
    required this.password,
    required this.rememberMe,
    required this.forgotPassword,
    required this.signIn,
    required this.orDivider,
    required this.continueWithGoogle,
    required this.noAccount,
    required this.createAccount,
    required this.createAccountTitle,
    required this.signUpSubtitle,
    required this.firstName,
    required this.lastName,
    required this.country,
    required this.selectCountry,
    required this.searchCountry,
    required this.searchLanguage,
    required this.noResults,
    required this.searchHint,
    required this.bmBrick,
    required this.bmBrickDesc,
    required this.bmAerated,
    required this.bmAeratedDesc,
    required this.bmBlock,
    required this.bmBlockDesc,
    required this.bmConcrete,
    required this.bmConcreteDesc,
    required this.bmStone,
    required this.bmStoneDesc,
    required this.bmEarth,
    required this.bmEarthDesc,
    required this.bmWood,
    required this.bmWoodDesc,
    required this.bmMetal,
    required this.bmMetalDesc,
    required this.bmPlant,
    required this.bmMixed,
    required this.noteMaterialSoon,
    required this.wallHeightLabel,
    required this.wallHeightHint,
    required this.wallHeightMapNote,
    required this.floorsUnderRoofHint,
    required this.wallHeightLegend,
    required this.doorsTitle,
    required this.doorsOuter,
    required this.doorsOuterNote,
    required this.doorsThree,
    required this.doorsOuterKindQ,
    required this.doorOldWood,
    required this.doorInsulated,
    required this.doorMetal,
    required this.doorGlass,
    required this.doorsPorchQ,
    required this.doorsInner,
    required this.doorsInnerQ,
    required this.doorsInnerNote,
    required this.innerInsulated,
    required this.innerPlain,
    required this.innerOpen,
    required this.innerNone,
    required this.doorsSoon,
    required this.languageHint,
    required this.confirmPassword,
    required this.pwRuleLength,
    required this.pwRuleUpper,
    required this.pwRuleLower,
    required this.pwRuleDigit,
    required this.pwRuleSpecial,
    required this.haveAccount,
    required this.completeProfileTitle,
    required this.completeProfileSubtitle,
    required this.saveAndContinue,
    required this.greeting,
    required this.greetingSubtitle,
    required this.contentPlaceholder,
    required this.signOut,
    required this.resetPasswordTitle,
    required this.resetPasswordBody,
    required this.send,
    required this.cancel,
    required this.resetPasswordSent,
    required this.fieldRequired,
    required this.invalidEmail,
    required this.passwordWeak,
    required this.passwordsDoNotMatch,
    required this.errorInvalidCredentials,
    required this.errorAccountExists,
    required this.backToSignIn,
    required this.errorEmailInUse,
    required this.errorTooManyRequests,
    required this.errorNetwork,
    required this.errorGeneric,
    required this.errorKept,
    required this.errorSessionExpired,
    required this.retry,
    required this.serverWakingUp,
    required this.serverWakingUpHint,
    required this.demoModeNotice,
    required this.resourceSolar,
    required this.resourceWind,
    required this.resourceHydro,
    required this.resourceGeothermal,
    required this.resourceBiomass,
    required this.comingSoon,
    required this.comingSoonMessage,
    required this.layerIrradiation,
    required this.layerPvProduction,
    required this.layerOptimumTilt,
    required this.irradiationTitle,
    required this.pvProductionTitle,
    required this.optimumTiltTitle,
    required this.legendIrradiation,
    required this.legendPvProduction,
    required this.legendOptimumTilt,
    required this.perYear,
    required this.searchAddress,
    required this.mapCountryHint,
    required this.mapCountryHintTouch,
    required this.searchDown,
    required this.searchDownTouch,
    required this.mapClickHint,
    required this.mapClickHintTouch,
    required this.selectedPoint,
    required this.exampleValuesNote,
    required this.south,
    required this.zoomIn,
    required this.zoomOut,
    required this.close,
    required this.noPlaceFound,
    required this.addressNumberUnknown,
    required this.mapLoadFailed,
    required this.noSolarDataHere,
    required this.layerWindSpeed,
    required this.layerPowerDensity,
    required this.layerByHeight,
    required this.windSpeedTitle,
    required this.powerDensityTitle,
    required this.atHeight,
    required this.legendWindSpeed,
    required this.legendPowerDensity,
    required this.noWindDataHere,
    required this.layerHydroPotential,
    required this.layerRiverFlow,
    required this.layerHead,
    required this.hydroPotentialTitle,
    required this.riverFlowTitle,
    required this.headTitle,
    required this.legendHydroPotential,
    required this.legendRiverFlow,
    required this.legendHead,
    required this.riverAway,
    required this.driestMonth,
    required this.averageFlow,
    required this.wettestMonth,
    required this.noHydroDataHere,
    required this.noHydroDataHereTouch,
    required this.ecologicalFlowNote,
    required this.flatReachNote,
    required this.layerGroundTemp,
    required this.layerAtDepth,
    required this.layerHeatFlow,
    required this.groundTempTitle,
    required this.depthTempTitle,
    required this.heatFlowTitle,
    required this.legendGroundTemp,
    required this.legendDepthTemp,
    required this.legendHeatFlow,
    required this.nearSurface,
    required this.noGeoDataHere,
    required this.noHeatFlowNearby,
    required this.depthEstimateNote,
    required this.layerBioDensity,
    required this.layerBioResource,
    required this.layerBioEnergy,
    required this.bioDensityTitle,
    required this.bioResourceTitle,
    required this.bioEnergyTitle,
    required this.legendBioDensity,
    required this.legendBioResource,
    required this.legendBioEnergy,
    required this.withinRadius,
    required this.cropResidues,
    required this.forestResidues,
    required this.homesHeated,
    required this.bioNote,
    required this.noBioDataHere,
    required this.navMap,
    required this.navAssessment,
    required this.navSaved,
    required this.navSavedShort,
    required this.assessContinue,
    required this.savedTitle,
    required this.savedHint,
    required this.savedValidity,
    required this.savedAnswered,
    required this.savedDeletion,
    required this.savedSearch,
    required this.savedNoMatch,
    required this.tierFree,
    required this.tierPremium,
    required this.reportDownload,
    required this.installersSearch,
    required this.flatLargestNote,
    required this.flatFloorAreaQ,
    required this.flatFloorAreaHelp,
    required this.flatFloorAreaOver,
    required this.needFlatArea,
    required this.savedNameHint,
    required this.savedNameEdit,
    required this.savedNameSave,
    required this.savedNew,
    required this.savedEmpty,
    required this.savedEmptyHint,
    required this.back,
    required this.backToMap,
    required this.seeResult,
    required this.resultSoon,
    required this.submitSaving,
    required this.submitDoneTitle,
    required this.submitDoneBody,
    required this.reportOpen,
    required this.reportMaking,
    required this.regenerate,
    required this.regenerateTitle,
    required this.regenerateBody,
    required this.regenerateDownloadCurrent,
    required this.newTree,
    required this.newTreeRow,
    required this.newTreeRowHint,
    required this.newHeightQ,
    required this.treeTallRange,
    required this.treeVeryTall,
    required this.newAddAnother,
    required this.newListTitle,
    required this.newEdit,
    required this.newRemove,
    required this.newOtherQ,
    required this.aroundTitle,
    required this.aroundHint,
    required this.aroundLoading,
    required this.map3dLoading,
    required this.aroundLoadFailed,
    required this.aroundHouse,
    required this.aroundMakeMine,
    required this.pinQ,
    required this.pinGood,
    required this.pinGoodDo,
    required this.pinWrong,
    required this.pinWrongDo,
    required this.pinRight,
    required this.addressWrong,
    required this.addressWrongDo,
    required this.pinMoveHint,
    required this.aroundGoneBuilding,
    required this.aroundGoneTree,
    required this.aroundBuilding,
    required this.aroundTree,
    required this.aroundTrees,
    required this.heightFromMap,
    required this.heightSuggested,
    required this.heightFromSatellite,
    required this.showAllFor,
    required this.aroundEstimate,
    required this.aroundFloorsHint,
    required this.placeTitle,
    required this.placeHint,
    required this.placePickOnMap,
    required this.placeChosen,
    required this.assessThisPlace,
    required this.buildingTitle,
    required this.buildingHint,
    required this.typeLabel,
    required this.typeHouse,
    required this.typeFlat,
    required this.floorsLabel,
    required this.peopleLabel,
    required this.surveyFromPlot,
    required this.surveyFromFlat,
    required this.livingFloorsLabel,
    required this.footprintLabel,
    required this.flatFloorLabel,
    required this.flatAreaLabel,
    required this.peopleShortQ,
    required this.cellarQ,
    required this.cellarLabel,
    required this.atticLabel,
    required this.atticNote,
    required this.heatNowOpt,
    required this.heatWantOpt,
    required this.heatNoOpt,
    required this.areaLabel,
    required this.eraBefore1960,
    required this.era1960,
    required this.era1990,
    required this.era2010,
    required this.insNone,
    required this.insThin,
    required this.insThick,
    required this.winSingle,
    required this.winTriple,
    required this.roofSmall,
    required this.roofMedium,
    required this.roofLarge,
    required this.faceSouth,
    required this.faceEastWest,
    required this.faceNorth,
    required this.pickOnMapHint,
    required this.pickOnMapHintTouch,
    required this.pickConfirm,
    required this.stepNumber,
    required this.toFirst,
    required this.resetAnswers,
    required this.resetStep,
    required this.resetStepAll,
    required this.resetTitle,
    required this.resetBody,
    required this.resetConfirm,
    required this.oneMore,
    required this.confirmTitle,
    required this.confirmBody,
    required this.confirmCheck,
    required this.confirmGo,
    required this.assessIntro,
    required this.audTitle,
    required this.audHome,
    required this.audHomeDesc,
    required this.audFarm,
    required this.audFarmDesc,
    required this.audBusiness,
    required this.audBusinessDesc,
    required this.audCommunity,
    required this.audCommunityDesc,
    required this.audVillage,
    required this.audVillageDesc,
    required this.audSite,
    required this.audSiteDesc,
    required this.usesTitle,
    required this.useAppliances,
    required this.useCooking,
    required this.useHeating,
    required this.useHotWater,
    required this.useCar,
    required this.usePumping,
    required this.powersTitle,
    required this.powersHint,
    required this.wantsTitle,
    required this.wantsHint,
    required this.newUsesTitle,
    required this.newUsesHint,
    required this.carHaveQ,
    required this.carHavePlan,
    required this.carPlanSoon,
    required this.carKmQ,
    required this.carChargeQ,
    required this.carChargeHome,
    required this.carChargeMixed,
    required this.carChargeElsewhere,
    required this.carElsewhereNote,
    required this.coolWhatQ,
    required this.coolWhole,
    required this.coolSome,
    required this.coolRoomsQ,
    required this.poolSizeQ,
    required this.poolCoverQ,
    required this.poolCovered,
    required this.poolOpen,
    required this.poolIndoor,
    required this.poolMonthsQ,
    required this.poolTempQ,
    required this.pumpSourceQ,
    required this.pumpWell,
    required this.pumpSurface,
    required this.pumpTank,
    required this.pumpDepthQ,
    required this.pumpLitresQ,
    required this.pumpByPower,
    required this.pumpWattsQ,
    required this.pumpHoursQ,
    required this.cookOftenQ,
    required this.cookRarely,
    required this.cookOnce,
    required this.cookMore,
    required this.wantsNow,
    required this.wantsNew,
    required this.useCooling,
    required this.usePool,
    required this.powElectricity,
    required this.powElecHeater,
    required this.powSolarPanels,
    required this.powStove,
    required this.powSolarWater,
    required this.powHeatPump,
    required this.powByHand,
    required this.bottlesAvgQ,
    required this.bottlesAvgHint,
    required this.generatorFuelQ,
    required this.generatorPriceLitreQ,
    required this.generatorPriceGallonQ,
    required this.generatorFuelTypeQ,
    required this.fuelDiesel,
    required this.fuelPetrol,
    required this.generatorFuelUnknownNote,
    required this.unitLitre,
    required this.unitGallon,
    required this.balconyNotDrawn,
    required this.balconyDrawIt,
    required this.eraTitle,
    required this.eraTitleFlat,
    required this.dontKnow,
    required this.renoTitle,
    required this.renoWalls,
    required this.renoRoof,
    required this.renoWindows,
    required this.renoHeating,
    required this.renoNone,
    required this.renoWhen,
    required this.ageRecent,
    required this.ageMiddle,
    required this.ageOld,
    required this.insTitle,
    required this.insWalls,
    required this.insRoof,
    required this.insFloor,
    required this.insMedium,
    required this.insInsulated,
    required this.helpCheck,
    required this.takePhoto,
    required this.insHelpWalls,
    required this.insHelpRoof,
    required this.roofSize,
    required this.noteRoofSize,
    required this.insWhere,
    required this.insRoofSlope,
    required this.insRoofAtticFloor,
    required this.insBoth,
    required this.noteRoofHeated,
    required this.insWallOutside,
    required this.insWallInside,
    required this.insWallCavity,
    required this.insThickness,
    required this.insRValue,
    required this.insROther,
    required this.noteInsR,
    required this.insMaterial,
    required this.noteInsMaterial,
    required this.fillRock,
    required this.fillRockDesc,
    required this.fillGlass,
    required this.fillGlassDesc,
    required this.fillEps,
    required this.fillEpsDesc,
    required this.fillGraphite,
    required this.fillGraphiteDesc,
    required this.fillPur,
    required this.fillPurDesc,
    required this.fillCellulose,
    required this.fillCelluloseDesc,
    required this.fillWood,
    required this.fillWoodDesc,
    required this.fillTraditional,
    required this.fillTraditionalDesc,
    required this.fillUnknownDesc,
    required this.noteRoofSoon,
    required this.flatSmallAsk,
    required this.flatSmallYes,
    required this.zoneFlatWall,
    required this.zoneFlatBalcony,
    required this.exclTapHintFlat,
    required this.keepPanels,
    required this.roofSideQ,
    required this.roofKeepInfo,
    required this.flatKeepInfo,
    required this.keepNothingNote,
    required this.keepWholeWall,
    required this.keepWholeBalcony,
    required this.keepPart,
    required this.keepPartWallHint,
    required this.keepRailingQ,
    required this.railFront,
    required this.railLeft,
    required this.railRight,
    required this.flatWallMain,
    required this.flatWallSide,
    required this.flatBalconyN,
    required this.keepYardTitle,
    required this.insHelpFloor,
    required this.winTitle,
    required this.winDoubleOld,
    required this.winDoubleNew,
    required this.winMix,
    required this.winHelpPanes,
    required this.winHelpDate,
    required this.srcTitle,
    required this.srcHint,
    required this.srcMains,
    required this.srcPipedGas,
    required this.srcDistrict,
    required this.srcBottles,
    required this.srcWood,
    required this.srcPellets,
    required this.srcGenerator,
    required this.srcNothing,
    required this.elecUseTitle,
    required this.monthNames,
    required this.dontKnowExact,
    required this.knowExact,
    required this.billNotMonthly,
    required this.yearElecQuestion,
    required this.yearPaidQuestion,
    required this.yearGasQuestion,
    required this.advanceNote,
    required this.districtHeatQ,
    required this.districtNotOnBill,
    required this.avgElecQuestion,
    required this.avgNote,
    required this.tooHigh,
    required this.elecTooLow,
    required this.sameMonthTwice,
    required this.billPhoto,
    required this.paidTitle,
    required this.avgPaidQuestion,
    required this.currencyLabel,
    required this.gasTitle,
    required this.gasUnitLabel,
    required this.gasUsed,
    required this.gasPaid,
    required this.unitLooksKwh,
    required this.unitLooksM3,
    required this.yes,
    required this.no,
    required this.fuelsTitle,
    required this.fuelFirewood,
    required this.fuelPellets,
    required this.pelletUnitBag,
    required this.pelletBagSizeQ,
    required this.pelletPriceQ,
    required this.bottlesWinterQ,
    required this.bottlesSummerQ,
    required this.bottlePriceQ,
    required this.districtSeasonQ,
    required this.districtAllYear,
    required this.districtHeatingSeason,
    required this.fuelDistrict,
    required this.spacesTitle,
    required this.spacesHint,
    required this.spRoof,
    required this.spGarden,
    required this.spLand,
    required this.spBalcony,
    required this.spNotSure,
    required this.spNowhere,
    required this.sizesTitle,
    required this.notSureNote,
    required this.sizeRoofLabel,
    required this.aboutM2,
    required this.exactSize,
    required this.facingQuestion,
    required this.faceFlat,
    required this.sizeGardenLabel,
    required this.sizeLandLabel,
    required this.sizeBalconyLabel,
    required this.landSmall,
    required this.landMedium,
    required this.landLarge,
    required this.noGarden,
    required this.drawOnMap,
    required this.balconySmall,
    required this.balconyLarge,
    required this.ownTitle,
    required this.ownHint,
    required this.ownYes,
    required this.ownBuilding,
    required this.ownRent,
    required this.ownShared,
    required this.noteAudience,
    required this.notePlace,
    required this.noteUses,
    required this.noteBuilding,
    required this.noteEra,
    required this.noteReno,
    required this.noteBuildingRoof,
    required this.noteEraRoof,
    required this.noteRenoRoof,
    required this.noteIns,
    required this.noteWin,
    required this.noteSrc,
    required this.noteElec,
    required this.noteGas,
    required this.noteFuels,
    required this.noteSpaces,
    required this.noteSizes,
    required this.noteOwn,
    required this.notePrio,
    required this.noteFollow,
    required this.noteNew,
    required this.woodM3Note,
    required this.woodCordNote,
    required this.unitsLabel,
    required this.unitsMetric,
    required this.unitsUs,
    required this.unitsMetricFeet,
    required this.plotSoon,
    required this.unitsChangeTitle,
    required this.unitsChangeBody,
    required this.unitsChangeConfirm,
    required this.assessBusyTitle,
    required this.assessBusyBody,
    required this.assessBusyContinue,
    required this.assessBusyNew,
    required this.woodKindQ,
    required this.woodHard,
    required this.woodSoft,
    required this.woodMixed,
    required this.woodPriceQ,
    required this.unsureLead,
    required this.unsureAmount,
    required this.unsurePrice,
    required this.unsureWood,
    required this.tipEra,
    required this.tipReno,
    required this.tipIns,
    required this.tipWin,
    required this.tipRiver,
    required this.cutsTitle,
    required this.cutsNever,
    required this.cutsHardly,
    required this.cutsMonthly,
    required this.cutsDaily,
    required this.cutLengthQ,
    required this.cutsLenShort,
    required this.cutsLenHours,
    required this.cutsLenDay,
    required this.indepQ,
    required this.noteCuts,
    required this.newRoadCrosses,
    required this.newTooBigPool,
    required this.newTooBigBuilding,
    required this.newTooBigOther,
    required this.prioTitle,
    required this.prioUpfront,
    required this.prioUpfrontDesc,
    required this.prioRunning,
    required this.prioRunningDesc,
    required this.prioEnv,
    required this.prioEnvDesc,
    required this.prioReliable,
    required this.prioReliableDesc,
    required this.prioBalanced,
    required this.prioBalancedDesc,
    required this.followTitle,
    required this.animalsQ,
    required this.animFew,
    required this.animWaste,
    required this.animNone,
    required this.riverFound,
    required this.riverThrough,
    required this.riverOthers,
    required this.riverCannot,
    required this.riverNotSure,
    required this.windFound,
    required this.windOpen,
    required this.windSome,
    required this.windLots,
    required this.checkingMap,
    required this.nothingMore,
    required this.exclTitle,
    required this.exclNo,
    required this.exclYes,
    required this.exclTapHint,
    required this.exclSketchNote,
    required this.exclSketchNoteHouse,
    required this.roofShapeLabel,
    required this.roofGable,
    required this.roofHip,
    required this.roofGambrel,
    required this.roofDutchGable,
    required this.zoneRoofWhole,
    required this.zoneSideLeft,
    required this.zoneSideRight,
    required this.rotateLeft,
    required this.rotateRight,
    required this.roofHidden,
    required this.markModeLabel,
    required this.markKeepFree,
    required this.markMissing,
    required this.keepFreeList,
    required this.missingList,
    required this.newKindQ,
    required this.newBuilding,
    required this.newPool,
    required this.newTrees,
    required this.newOther,
    required this.newWhereQ,
    required this.newTitle,
    required this.newNo,
    required this.newYes,
    required this.newWhereHint,
    required this.newWhereHintTouch,
    required this.newMapNote,
    required this.newMarked,
    required this.newMarkedTouch,
    required this.newSizeQ,
    required this.newSizeSmall,
    required this.newSizeMedium,
    required this.newSizeLarge,
    required this.newTreeQ,
    required this.treeLow,
    required this.treeMedium,
    required this.treeTall,
    required this.newDraw,
    required this.newDrawHint,
    required this.newDrawHintTouch,
    required this.newDrawLine,
    required this.newDrawLineHint,
    required this.newRowLength,
    required this.plotTitle,
    required this.plotNote,
    required this.plotArea,
    required this.plotReset,
    required this.plotNone,
    required this.homeTitle,
    required this.homeNote,
    required this.homeTurn,
    required this.roofFromMap,
    required this.roofPitchLabel,
    required this.pitchLow,
    required this.pitchMedium,
    required this.pitchSteep,
    required this.onRoofLabel,
    required this.onRoofHint,
    required this.onRoofHintTouch,
    required this.roofChimney,
    required this.roofSkylight,
    required this.roofDormer,
    required this.roofOther,
    required this.onWallLabel,
    required this.wallBalcony,
    required this.onWallHint,
    required this.onWallHintTouch,
    required this.compassShort,
    required this.levelN,
    required this.blockTitle,
    required this.blockNote,
    required this.limitN,
    required this.roofTooClose,
    required this.roofFull,
    required this.blockFloorsQ,
    required this.flatFloorQ,
    required this.floorRuleGroundOne,
    required this.floorRuleGroundZero,
    required this.floorRuleSkips,
    required this.floorRuleCount,
    required this.flatFloorTooHigh,
    required this.flatWhereLabel,
    required this.flatTurnNote,
    required this.flatSizesFirst,
    required this.flatTooTall,
    required this.flatApproxNote,
    required this.flatShapesSoon,
    required this.flatTool,
    required this.flatHint,
    required this.flatHintTouch,
    required this.groundFloor,
    required this.floorN,
    required this.flatLengthA,
    required this.flatWidthB,
    required this.flatHeightC,
    required this.flatWindowsTitle,
    required this.windowSizeLabel,
    required this.windowSizeFirst,
    required this.windowRow,
    required this.flatHasBalcony,
    required this.flatBalconyQ,
    required this.balconyOne,
    required this.balconyTwo,
    required this.flatCornerNote,
    required this.balconySideHint,
    required this.balconySideHintTouch,
    required this.balconyLengthLabel,
    required this.yardNoneOrShared,
    required this.yardOnlyOwnNote,
    required this.needFloors,
    required this.needFlat,
    required this.flatTooSmall,
    required this.needMainBuilding,
    required this.needWindow,
    required this.needYardAnswer,
    required this.needYard,
    required this.flatSummaryTitle,
    required this.flatSummaryFix,
    required this.summaryBlock,
    required this.flatArea,
    required this.flatWindowsTool,
    required this.flatWindowsHint,
    required this.flatWindowsHintTouch,
    required this.windowTooBig,
    required this.windowNoRoom,
    required this.flatWindowsCount,
    required this.yardLengthLabel,
    required this.yardDragHint,
    required this.yardQ,
    required this.yardShared,
    required this.yardOwn,
    required this.yardTool,
    required this.yardHint,
    required this.yardHintTouch,
    required this.newDrawDone,
    required this.newRotate,
    required this.newRoadPushed,
    required this.newDrawArea,
    required this.newUseQ,
    required this.newUseNo,
    required this.newUseUnsure,
    required this.zoneRoofFront,
    required this.zoneRoofBack,
    required this.zoneRoofLeft,
    required this.zoneRoofRight,
    required this.zoneFrontYard,
    required this.zoneBackYard,
    required this.markOnMap,
    required this.whyLabel,
    required this.peopleTitle,
    required this.notePeople,
    required this.peopleManyWarn,
    required this.peopleFewer,
    required this.peopleMore,
    required this.peopleRow,
    required this.matLabel,
    required this.matHint,
    required this.matBrick,
    required this.matConcrete,
    required this.matWood,
    required this.matStone,
    required this.bottleSizeQ,
    required this.bottleSizeNote,
    required this.numberMaybeGrouped,
    required this.bottleLitresQ,
    required this.bottleLitresBottle,
    required this.bottleLitresGas,
    required this.bottleLitresWhy,
    required this.woodUnitStacked,
    required this.woodUnitLoose,
    required this.woodUnitSolid,
    required this.woodUnitQuintal,
    required this.woodLooseNote,
    required this.woodSolidNote,
    required this.animCrops,
    required this.animKindsQ,
    required this.animCattle,
    required this.animPigs,
    required this.animPoultry,
    required this.animHorses,
    required this.animSheep,
    required this.animalsNote,
    required this.foodWasteQ,
    required this.cropsQ,
    required this.cropMaize,
    required this.cropWheat,
    required this.cropSunflower,
    required this.cropRapeseed,
    required this.cropVineyard,
    required this.cropsNote,
    required this.keepNotWanted,
    required this.thingChimney,
    required this.thingWindow,
    required this.keepSizeQ,
    required this.keepGiveSize,
    required this.keepRestNote,
    required this.widthLabel,
    required this.heightLabel,
    required this.whyReach,
    required this.whyRules,
    required this.dirFront,
    required this.fuelsHint,
    required this.navInstallers,
    required this.navInstallersShort,
    required this.installersCategory,
    required this.installersCategoryCount,
    required this.regionCounty,
    required this.regionState,
    required this.regionLand,
    required this.regionProvince,
    required this.regionRegion,
    required this.regionCanton,
    required this.regionDistrict,
    required this.regionMunicipality,
    required this.regionPrefecture,
    required this.installersResults,
    required this.installersNone,
    required this.installersEmpty,
    required this.installersWholeCountry,
    required this.installersCall,
    required this.installersCopy,
    required this.installersCopied,
    required this.sysRooftopPv,
    required this.sysPlugInPv,
    required this.sysBattery,
    required this.sysSolarWaterHeater,
    required this.sysAirHeatPump,
    required this.sysGroundHeatPump,
    required this.sysSmallWind,
    required this.sysMicroHydro,
    required this.sysLogBoiler,
    required this.sysPelletBoiler,
    required this.sysBiogas,
    required this.roofSumFromDrawing,
    required this.roofSumShape,
    required this.roofSumRidge,
    required this.roofSumPanels,
    required this.roofSumUsable,
    required this.roofSumWays,
    required this.roofSumFlatPanels,
    required this.roofSumNote,
    required this.roofSumFix,
    required this.roofSumNoPanels,
    required this.gardenFromPlot,
    required this.gardenFreeQ,
    required this.gardenFreeAll,
    required this.gardenFreePart,
    required this.gardenFreeNone,
    required this.gardenDrawButton,
    required this.gardenDrawAgain,
    required this.gardenDrawn,
    required this.gardenDrawTitle,
    required this.gardenDrawNote,
    required this.gardenDrawClear,
    required this.homeNotOnMap,
    required this.homeDrawnTitle,
    required this.homeNearest,
    required this.homeRoad,
    required this.homeAddPart,
    required this.homePartApart,
    required this.homeSizeApart,
    required this.homeCover,
    required this.homeCoverBlock,
    required this.heightTooLow,
    required this.homeBuiltQ,
    required this.homeBuiltYes,
    required this.homeBuiltNo,
    required this.homePlannedTitle,
    required this.homePlannedText,
    required this.homeCoverOff,
    required this.homeCoverTree,
    required this.homeOnRoad,
    required this.homeRoadOk,
    required this.landElsewhereSoon,
  });

  final String tagline;
  final String language;
  final String switchToDark;
  final String switchToLight;
  final String welcomeBack;
  final String signInSubtitle;
  final String email;
  final String password;
  final String rememberMe;
  final String forgotPassword;
  final String signIn;
  final String orDivider;
  final String continueWithGoogle;
  final String noAccount;
  final String createAccount;
  final String createAccountTitle;
  final String signUpSubtitle;
  final String firstName;
  final String lastName;
  final String country;
  final String selectCountry;
  final String searchCountry;
  final String searchLanguage;
  final String noResults;
  final String searchHint;

  // What a house is built of, in the words people use there (Gál Timea, 2026-12-05).
  final String bmBrick;
  final String bmBrickDesc;
  final String bmAerated;
  final String bmAeratedDesc;
  final String bmBlock;
  final String bmBlockDesc;
  final String bmConcrete;
  final String bmConcreteDesc;
  final String bmStone;
  final String bmStoneDesc;
  final String bmEarth;
  final String bmEarthDesc;
  final String bmWood;
  final String bmWoodDesc;
  final String bmMetal;
  final String bmMetalDesc;
  final String bmPlant;
  final String bmMixed;
  final String noteMaterialSoon;
  final String wallHeightLabel;
  final String wallHeightHint;
  final String wallHeightMapNote;
  final String floorsUnderRoofHint;
  final String wallHeightLegend;

  // The doors (Gál Timea, 2026-12-05).
  final String doorsTitle;
  final String doorsOuter;
  final String doorsOuterNote;
  final String doorsThree;
  final String doorsOuterKindQ;
  final String doorOldWood;
  final String doorInsulated;
  final String doorMetal;
  final String doorGlass;
  final String doorsPorchQ;
  final String doorsInner;
  final String doorsInnerQ;
  final String doorsInnerNote;
  final String innerInsulated;
  final String innerPlain;
  final String innerOpen;
  final String innerNone;
  final String doorsSoon;
  final String languageHint;
  final String confirmPassword;
  final String pwRuleLength;
  final String pwRuleUpper;
  final String pwRuleLower;
  final String pwRuleDigit;
  final String pwRuleSpecial;
  final String haveAccount;
  final String completeProfileTitle;
  final String completeProfileSubtitle;
  final String saveAndContinue;
  /// Use {name} where the first name goes.
  final String greeting;
  final String greetingSubtitle;
  final String contentPlaceholder;
  final String signOut;
  final String resetPasswordTitle;
  final String resetPasswordBody;
  final String send;
  final String cancel;
  final String resetPasswordSent;
  final String fieldRequired;
  final String invalidEmail;
  final String passwordWeak;
  final String passwordsDoNotMatch;
  final String errorInvalidCredentials;
  final String errorAccountExists;
  final String backToSignIn;
  final String errorEmailInUse;
  final String errorTooManyRequests;
  final String errorNetwork;
  final String errorGeneric;

  /// Something went wrong with an assessment: sorry, the answers are kept, try again later (Gál Timea, 2026-12-05).
  final String errorKept;
  final String errorSessionExpired;
  final String retry;
  final String serverWakingUp;
  final String serverWakingUpHint;
  final String demoModeNotice;

  // Home: resource map
  final String resourceSolar;
  final String resourceWind;
  final String resourceHydro;
  final String resourceGeothermal;
  final String resourceBiomass;
  /// Short badge on resources that are not ready yet.
  final String comingSoon;
  /// Use {resource} where the resource name goes.
  final String comingSoonMessage;
  final String layerIrradiation;
  final String layerPvProduction;
  final String layerOptimumTilt;
  final String irradiationTitle;
  final String pvProductionTitle;
  final String optimumTiltTitle;
  final String legendIrradiation;
  final String legendPvProduction;
  final String legendOptimumTilt;
  final String perYear;
  final String searchAddress;
  /// Use {country} where the country name goes.
  final String mapCountryHint;
  /// The same on a phone-sized screen: tap instead of click (Gál Timea, 2026-11-29).
  final String mapCountryHintTouch;

  /// The address search cannot answer (its daily limit reached, or down): the team is told by
  /// email; the place can still be clicked on the map (Gál Timea, 2026-11-29).
  final String searchDown;
  /// The same on a phone-sized screen: tap instead of click (Gál Timea, 2026-11-29).
  final String searchDownTouch;
  final String mapClickHint;
  /// The same on a phone-sized screen: tap instead of click (Gál Timea, 2026-11-29).
  final String mapClickHintTouch;
  final String selectedPoint;
  final String exampleValuesNote;
  final String south;
  final String zoomIn;
  final String zoomOut;
  final String close;
  final String noPlaceFound;

  /// A house number typed that the map does not know: choose the street or village.
  final String addressNumberUnknown;
  final String mapLoadFailed;
  final String noSolarDataHere;

  // Home: wind map
  final String layerWindSpeed;
  final String layerPowerDensity;
  final String layerByHeight;
  final String windSpeedTitle;
  final String powerDensityTitle;
  /// Use {height} where the height in metres goes.
  final String atHeight;
  /// Use {height} where the height in metres goes.
  final String legendWindSpeed;
  final String legendPowerDensity;
  final String noWindDataHere;
  final String layerHydroPotential;
  final String layerRiverFlow;
  final String layerHead;
  final String hydroPotentialTitle;
  final String riverFlowTitle;
  final String headTitle;
  final String legendHydroPotential;
  final String legendRiverFlow;
  final String legendHead;
  final String riverAway;
  final String driestMonth;
  final String averageFlow;
  final String wettestMonth;
  final String noHydroDataHere;
  /// The same on a phone-sized screen: tap instead of click (Gál Timea, 2026-11-29).
  final String noHydroDataHereTouch;
  final String ecologicalFlowNote;
  final String flatReachNote;
  final String layerGroundTemp;
  final String layerAtDepth;
  final String layerHeatFlow;
  final String groundTempTitle;
  final String depthTempTitle;
  final String heatFlowTitle;
  final String legendGroundTemp;
  final String legendDepthTemp;
  final String legendHeatFlow;
  final String nearSurface;
  final String noGeoDataHere;
  final String noHeatFlowNearby;
  final String depthEstimateNote;
  final String layerBioDensity;
  final String layerBioResource;
  final String layerBioEnergy;
  final String bioDensityTitle;
  final String bioResourceTitle;
  final String bioEnergyTitle;
  final String legendBioDensity;
  final String legendBioResource;
  final String legendBioEnergy;
  final String withinRadius;
  final String cropResidues;
  final String forestResidues;
  final String homesHeated;
  final String bioNote;
  final String noBioDataHere;

  /// Header tabs: the map, the assessment, the saved assessments (short form on phones).
  final String navMap;
  final String navAssessment;
  final String navSaved;
  final String navSavedShort;

  /// Assessment start page.
  final String assessContinue;

  /// Saved assessments page.
  final String savedTitle;
  final String savedHint;

  /// A saved assessment's dates: its report's validity, the day it was answered, and when it is deleted
  /// (3 years after answering) (Gál Timea, 2026-12-15).
  final String savedValidity;
  final String savedAnswered;
  final String savedDeletion;

  /// Searching the saved assessments by name or report number, and the person's own name for one
  /// (Gál Timea, 2026-12-15).
  final String savedSearch;

  /// The search found nothing among the saved assessments (Gál Timea, 2026-12-15).
  final String savedNoMatch;

  /// The report type on a saved assessment, shown in capitals (Gál Timea, 2026-12-15).
  final String tierFree;
  final String tierPremium;

  /// Over the download icon on a saved assessment (Gál Timea, 2026-12-15).
  final String reportDownload;

  /// The search over the installing companies: by name only (Gál Timea, 2026-12-15).
  final String installersSearch;

  /// A flat in a block that is not a rectangle: its largest sizes, and its real floor area (Gál Timea, 2026-12-16).
  final String flatLargestNote;
  final String flatFloorAreaQ;
  final String flatFloorAreaHelp;
  final String flatFloorAreaOver;
  final String needFlatArea;
  final String savedNameHint;
  final String savedNameEdit;
  final String savedNameSave;
  final String savedNew;
  final String savedEmpty;
  final String savedEmptyHint;

  /// The home assessment's six steps.
  final String back;
  final String backToMap;
  final String seeResult;
  final String resultSoon;

  /// While the finished assessment is sent.
  final String submitSaving;
  final String submitDoneTitle;

  /// After it is kept: {number} is the report number (WSE-2026-11-00417).
  final String submitDoneBody;
  String submitDoneBodyFor(String number) => submitDoneBody.replaceAll('{number}', number);

  /// The button that downloads and opens the PDF report of a kept assessment.
  final String reportOpen;

  /// While the report is being made on the server.
  final String reportMaking;

  /// The updated report (PREMIUM2): making it again with today's data replaces the stored one (Gál Timea, 2026-12-15).
  final String regenerate;
  final String regenerateTitle;
  final String regenerateBody;
  final String regenerateDownloadCurrent;

  /// Things at the place the map does not show, several of them (Gál Timea, 2026-11-29).
  final String newTree;

  /// A row of trees: drawn around on the map (Gál Timea, 2026-11-29).
  final String newTreeRow;

  /// {tree}: the "A tree" choice.
  final String newTreeRowHint;
  String newTreeRowHintFor(String tree) => newTreeRowHint.replaceAll('{tree}', tree);
  /// The height of a tree or a building, asked in bands.
  final String newHeightQ;
  /// A tree 10–20 m: {size} is the range.
  final String treeTallRange;
  String treeTallRangeFor(String size) => treeTallRange.replaceAll('{size}', size);
  /// A tree over 20 m: {size} is the limit.
  final String treeVeryTall;
  String treeVeryTallFor(String size) => treeVeryTall.replaceAll('{size}', size);
  final String newAddAnother;
  final String newListTitle;
  final String newEdit;
  final String newRemove;

  /// The buildings at the place and around it, each with its height (Gál Timea, 2026-11-29).
  final String newOtherQ;
  final String aroundTitle;
  final String aroundHint;

  /// While the buildings and trees around load; the step waits (Gál Timea, 2026-11-29).
  final String aroundLoading;
  final String map3dLoading;
  final String aroundLoadFailed;
  final String aroundHouse;

  /// Another building around is the person's own: it becomes the one at the place (Gál Timea, 2026-11-29).
  final String aroundMakeMine;

  /// Whether the pin is where their home is, on a card of its own (KAN-347, Gál Timea, 2026-12-28): all
  /// is right, the pin is moved on the map, their building is drawn ([homeNotOnMap]), or the address typed again.
  final String pinQ;
  final String pinGood;
  final String pinGoodDo;
  final String pinWrong;
  final String pinWrongDo;
  final String pinRight;
  final String addressWrong;
  final String addressWrongDo;

  /// While the pin is moved: what to tap.
  final String pinMoveHint;

  /// A building pulled down / a tree cut since the map was made: it shades nothing any more.
  final String aroundGoneBuilding;
  final String aroundGoneTree;

  /// {n}: its number in the list.
  final String aroundBuilding;
  String aroundBuildingFor(int n) => aroundBuilding.replaceAll('{n}', '$n');
  String homeCoversFor(int n) => homeCover.replaceAll('{n}', '$n');
  String flatTooTallFor(String h) => flatTooTall.replaceAll('{h}', h);
  String heightTooLowFor(int n, String min) => heightTooLow.replaceAll('{n}', '$n').replaceAll('{min}', min);
  String homeCoversTreeFor(int n) => homeCoverTree.replaceAll('{n}', '$n');

  /// A tree from the map around the place. {n}: its number among the trees.
  final String aroundTree;
  String aroundTreeFor(int n) => aroundTree.replaceAll('{n}', '$n');

  /// The trees around as one group, opened to see them one by one. {n}: how many.
  final String aroundTrees;
  String aroundTreesFor(int n) => aroundTrees.replaceAll('{n}', '$n');
  final String heightFromMap;
  final String heightSuggested;

  /// A tree's height read from the canopy height map (satellite).
  final String heightFromSatellite;
  /// {n}: how many there are.
  final String showAllFor;
  String showAllForCount(int n) => showAllFor.replaceAll('{n}', '$n');

  /// Under the buildings around: their heights are our estimates, to check (Gál Timea, 2026-11-29).
  final String aroundEstimate;

  /// How to count a building's levels: rows of windows, 3 m each (Gál Timea, 2026-11-29; 3 m since the engineer, 2026-12-03).
  final String aroundFloorsHint;
  final String placeTitle;
  final String placeHint;
  final String placePickOnMap;
  final String placeChosen;
  final String assessThisPlace;
  final String buildingTitle;
  final String buildingHint;
  final String typeLabel;
  final String typeHouse;
  final String typeFlat;
  final String floorsLabel;
  final String peopleLabel;

  /// The building step from the survey of the plot or flat (Gál Timea, 2026-12-04).
  final String surveyFromPlot;
  final String surveyFromFlat;
  final String livingFloorsLabel;
  final String footprintLabel;
  final String flatFloorLabel;
  final String flatAreaLabel;
  final String peopleShortQ;
  final String cellarQ;
  final String cellarLabel;
  final String atticLabel;
  final String atticNote;
  final String heatNowOpt;
  final String heatWantOpt;
  final String heatNoOpt;
  final String areaLabel;
  final String eraBefore1960;
  final String era1960;
  final String era1990;
  final String era2010;
  final String insNone;
  final String insThin;
  final String insThick;
  final String winSingle;
  final String winTriple;
  final String roofSmall;
  final String roofMedium;
  final String roofLarge;
  final String faceSouth;
  final String faceEastWest;
  final String faceNorth;

  /// Banner on the map while a place is being chosen for the assessment.
  final String pickOnMapHint;
  /// The same on a phone-sized screen: tap instead of click (Gál Timea, 2026-11-29).
  final String pickOnMapHintTouch;
  final String pickConfirm;
  final String stepNumber;
  final String toFirst;
  final String resetAnswers;

  /// Clears only what was given in the step on screen.
  final String resetStep;

  /// Clears every part of a step made of parts (the flat in a block).
  final String resetStepAll;
  final String resetTitle;
  final String resetBody;
  final String resetConfirm;
  final String oneMore;
  final String confirmTitle;
  final String confirmBody;
  final String confirmCheck;
  final String confirmGo;
  final String assessIntro;
  final String audTitle;
  final String audHome;
  final String audHomeDesc;
  final String audFarm;
  final String audFarmDesc;
  final String audBusiness;
  final String audBusinessDesc;
  final String audCommunity;
  final String audCommunityDesc;
  final String audVillage;
  final String audVillageDesc;
  final String audSite;
  final String audSiteDesc;
  final String usesTitle;
  final String useAppliances;
  final String useCooking;
  final String useHeating;
  final String useHotWater;
  final String useCar;
  final String usePumping;
  final String powersTitle;
  final String powersHint;
  final String wantsTitle;
  final String wantsHint;

  /// The questions about the uses ticked as new (Gál Timea, 2026-12-05).
  final String newUsesTitle;
  final String newUsesHint;
  final String carHaveQ;
  final String carHavePlan;
  final String carPlanSoon;
  final String carKmQ;
  final String carChargeQ;
  final String carChargeHome;
  final String carChargeMixed;
  final String carChargeElsewhere;
  final String carElsewhereNote;
  final String coolWhatQ;
  final String coolWhole;
  final String coolSome;
  final String coolRoomsQ;
  final String poolSizeQ;
  final String poolCoverQ;
  final String poolCovered;
  final String poolOpen;
  final String poolIndoor;
  final String poolMonthsQ;
  final String poolTempQ;
  final String pumpSourceQ;
  final String pumpWell;
  final String pumpSurface;
  final String pumpTank;
  final String pumpDepthQ;
  final String pumpLitresQ;
  final String pumpByPower;
  final String pumpWattsQ;
  final String pumpHoursQ;
  final String cookOftenQ;
  final String cookRarely;
  final String cookOnce;
  final String cookMore;
  final String wantsNow;
  final String wantsNew;
  final String useCooling;
  final String usePool;
  final String powElectricity;
  final String powElecHeater;
  final String powSolarPanels;
  final String powStove;
  final String powSolarWater;
  final String powHeatPump;
  final String powByHand;
  final String bottlesAvgQ;
  final String bottlesAvgHint;
  final String generatorFuelQ;
  final String generatorPriceLitreQ;
  final String generatorPriceGallonQ;

  /// What the generator runs on: diesel, petrol or "I don't know" (KAN-216, Gál Timea, 2026-12-19).
  final String generatorFuelTypeQ;
  final String fuelDiesel;
  final String fuelPetrol;
  final String generatorFuelUnknownNote;

  /// The word for the unit, shown after its symbol: "l (litre)", "gal (gallon)" (Gál Timea, 2026-12-04).
  final String unitLitre;
  final String unitGallon;
  final String balconyNotDrawn;
  final String balconyDrawIt;
  final String eraTitle;
  final String eraTitleFlat;
  final String dontKnow;
  final String renoTitle;
  final String renoWalls;
  final String renoRoof;
  final String renoWindows;
  final String renoHeating;
  final String renoNone;
  final String renoWhen;
  final String ageRecent;
  final String ageMiddle;
  final String ageOld;
  final String insTitle;
  final String insWalls;
  final String insRoof;
  final String insFloor;
  final String insMedium;
  final String insInsulated;
  final String helpCheck;
  final String takePhoto;
  final String insHelpWalls;
  final String insHelpRoof;

  // The roof's size and where, how thick and of what the wall and roof insulation is (Gál Timea, 2026-12-05).
  final String roofSize;
  final String noteRoofSize;
  final String insWhere;
  final String insRoofSlope;
  final String insRoofAtticFloor;
  final String insBoth;
  final String noteRoofHeated;
  final String insWallOutside;
  final String insWallInside;
  final String insWallCavity;
  final String insThickness;
  final String insRValue;
  final String insROther;
  final String noteInsR;
  final String insMaterial;
  final String noteInsMaterial;
  final String fillRock;
  final String fillRockDesc;
  final String fillGlass;
  final String fillGlassDesc;
  final String fillEps;
  final String fillEpsDesc;
  final String fillGraphite;
  final String fillGraphiteDesc;
  final String fillPur;
  final String fillPurDesc;
  final String fillCellulose;
  final String fillCelluloseDesc;
  final String fillWood;
  final String fillWoodDesc;
  final String fillTraditional;
  final String fillTraditionalDesc;
  final String fillUnknownDesc;
  final String noteRoofSoon;
  final String flatSmallAsk;
  final String flatSmallYes;
  final String zoneFlatWall;
  final String zoneFlatBalcony;
  final String exclTapHintFlat;
  final String keepPanels;
  final String roofSideQ;
  final String roofKeepInfo;
  final String flatKeepInfo;
  final String keepNothingNote;
  final String keepWholeWall;
  final String keepWholeBalcony;
  final String keepPart;
  final String keepPartWallHint;
  final String keepRailingQ;
  final String railFront;
  final String railLeft;
  final String railRight;
  final String flatWallMain;
  final String flatWallSide;
  final String flatBalconyN;
  final String keepYardTitle;
  final String insHelpFloor;
  final String winTitle;
  final String winDoubleOld;
  final String winDoubleNew;
  final String winMix;
  final String winHelpPanes;
  final String winHelpDate;
  final String srcTitle;
  final String srcHint;
  final String srcMains;
  final String srcPipedGas;
  final String srcDistrict;
  final String srcBottles;
  final String srcWood;
  final String srcPellets;
  final String srcGenerator;
  final String srcNothing;
  final String elecUseTitle;
  final String monthNames;
  final String dontKnowExact;
  final String knowExact;

  /// Bills that are not monthly (a yearly total instead), advances, and district heat on the bill.
  final String billNotMonthly;
  final String yearElecQuestion;
  final String yearPaidQuestion;
  final String yearGasQuestion;
  final String advanceNote;
  final String districtHeatQ;
  final String districtNotOnBill;
  final String avgElecQuestion;
  final String avgNote;
  final String tooHigh;

  /// Under 50 kWh of electricity in a month: very little for a home.
  final String elecTooLow;
  final String sameMonthTwice;
  final String billPhoto;
  final String paidTitle;
  final String avgPaidQuestion;
  final String currencyLabel;
  final String gasTitle;
  final String gasUnitLabel;
  final String gasUsed;
  final String gasPaid;
  final String unitLooksKwh;
  final String unitLooksM3;
  final String yes;
  final String no;
  final String fuelsTitle;
  final String fuelFirewood;
  final String fuelPellets;

  /// "bag (15 kg)" and the question about the bag's weight.
  final String pelletUnitBag;
  final String pelletBagSizeQ;
  /// {amount}: one of the unit the pellets were given in ("bag (15 kg)", "1 kg", "1 t").
  final String pelletPriceQ;
  String pelletPriceQFor(String amount) => pelletPriceQ.replaceAll('{amount}', amount);

  /// Bottled gas in a winter and a summer month (decided with Gál Timea, 2026-11-21).
  final String bottlesWinterQ;
  final String bottlesSummerQ;
  final String bottlePriceQ;

  /// District heating paid all year or only in the heating season.
  final String districtSeasonQ;
  final String districtAllYear;
  final String districtHeatingSeason;
  final String fuelDistrict;
  final String spacesTitle;
  final String spacesHint;
  final String spRoof;
  final String spGarden;
  final String spLand;
  final String spBalcony;
  final String spNotSure;
  final String spNowhere;
  final String sizesTitle;
  final String notSureNote;
  final String sizeRoofLabel;
  final String aboutM2;
  final String exactSize;
  final String facingQuestion;
  final String faceFlat;
  final String sizeGardenLabel;
  final String sizeLandLabel;
  final String sizeBalconyLabel;
  final String landSmall;
  final String landMedium;
  final String landLarge;
  final String noGarden;
  final String drawOnMap;
  final String balconySmall;
  final String balconyLarge;
  final String ownTitle;
  final String ownHint;
  final String ownYes;
  final String ownBuilding;
  final String ownRent;
  final String ownShared;
  final String noteAudience;
  final String notePlace;
  final String noteUses;
  final String noteBuilding;
  final String noteEra;
  final String noteReno;

  /// The same questions asked for the roof's load (no heating): why we ask.
  final String noteBuildingRoof;
  final String noteEraRoof;
  final String noteRenoRoof;
  final String noteIns;
  final String noteWin;
  final String noteSrc;
  final String noteElec;
  final String noteGas;
  final String noteFuels;
  final String noteSpaces;
  final String noteSizes;
  final String noteOwn;
  final String notePrio;
  final String noteFollow;
  final String noteNew;
  final String woodM3Note;

  /// What a cord of firewood is (US units).
  final String woodCordNote;

  /// The unit choice in the language menu.
  final String unitsLabel;
  final String unitsMetric;
  final String unitsUs;

  /// Coming soon (Gál Timea, 2026-12-05): lengths in feet with the rest metric, and land in plots.
  final String unitsMetricFeet;
  final String plotSoon;

  /// Switching units with an assessment under way: it must start again.
  final String unitsChangeTitle;
  final String unitsChangeBody;
  final String unitsChangeConfirm;

  /// "Assess this place" with an assessment of another place under way.
  final String assessBusyTitle;
  final String assessBusyBody;
  final String assessBusyContinue;
  final String assessBusyNew;
  final String woodKindQ;
  final String woodHard;
  final String woodSoft;
  final String woodMixed;
  final String woodPriceQ;
  final String unsureLead;
  final String unsureAmount;
  final String unsurePrice;
  final String unsureWood;
  final String tipEra;
  final String tipReno;
  final String tipIns;
  final String tipWin;
  final String tipRiver;
  final String cutsTitle;
  final String cutsNever;
  final String cutsHardly;
  final String cutsMonthly;
  final String cutsDaily;
  final String cutLengthQ;
  final String cutsLenShort;
  final String cutsLenHours;
  final String cutsLenDay;
  final String indepQ;
  final String noteCuts;
  final String newRoadCrosses;
  final String newTooBigPool;
  final String newTooBigBuilding;
  final String newTooBigOther;
  final String prioTitle;
  final String prioUpfront;
  final String prioUpfrontDesc;
  final String prioRunning;
  final String prioRunningDesc;
  final String prioEnv;
  final String prioEnvDesc;
  final String prioReliable;
  final String prioReliableDesc;
  final String prioBalanced;
  final String prioBalancedDesc;
  final String followTitle;
  final String animalsQ;
  final String animFew;
  final String animWaste;
  final String animNone;
  final String riverFound;
  final String riverThrough;
  final String riverOthers;
  final String riverCannot;
  final String riverNotSure;
  final String windFound;
  final String windOpen;
  final String windSome;
  final String windLots;
  final String checkingMap;
  final String nothingMore;
  final String exclTitle;
  final String exclNo;
  final String exclYes;
  final String exclTapHint;
  final String exclSketchNote;
  final String exclSketchNoteHouse;
  final String roofShapeLabel;
  final String roofGable;
  final String roofHip;
  final String roofGambrel;
  final String roofDutchGable;
  final String zoneRoofWhole;
  final String zoneSideLeft;
  final String zoneSideRight;
  final String rotateLeft;
  final String rotateRight;
  final String roofHidden;
  final String markModeLabel;
  final String markKeepFree;
  final String markMissing;
  final String keepFreeList;
  final String missingList;
  final String newKindQ;
  final String newBuilding;
  final String newPool;
  final String newTrees;
  final String newOther;
  final String newWhereQ;
  final String newTitle;
  final String newNo;
  final String newYes;
  final String newWhereHint;
  /// The same on a phone-sized screen: tap instead of click (Gál Timea, 2026-11-29).
  final String newWhereHintTouch;
  final String newMapNote;
  final String newMarked;
  /// The same on a phone-sized screen: tap instead of click (Gál Timea, 2026-11-29).
  final String newMarkedTouch;
  final String newSizeQ;
  final String newSizeSmall;
  final String newSizeMedium;
  final String newSizeLarge;
  final String newTreeQ;
  final String treeLow;
  final String treeMedium;
  final String treeTall;
  final String newDraw;
  final String newDrawHint;
  /// The same on a phone-sized screen: tap instead of click (Gál Timea, 2026-11-29).
  final String newDrawHintTouch;

  /// A row of trees is drawn as a line, and its length shown (Gál Timea, 2026-11-29).
  final String newDrawLine;
  final String newDrawLineHint;

  /// {length}: the line drawn.
  final String newRowLength;
  String newRowLengthFor(String length) => newRowLength.replaceAll('{length}', length);

  /// The plot step: our estimate of the person's plot, whose corners they drag.
  final String plotTitle;
  final String plotNote;
  final String plotArea;
  String plotAreaFor(String area) => plotArea.replaceAll('{area}', area);
  final String plotReset;
  final String plotNone;

  /// The 3D picture of the person's home: its roof, what is on it, its balconies.
  final String homeTitle;
  final String homeNote;
  final String homeTurn;
  final String roofFromMap;
  final String roofPitchLabel;
  final String pitchLow;
  final String pitchMedium;
  final String pitchSteep;
  final String onRoofLabel;
  final String onRoofHint;
  final String onRoofHintTouch;
  final String roofChimney;
  final String roofSkylight;
  final String roofDormer;
  final String roofOther;
  final String onWallLabel;
  final String wallBalcony;
  final String onWallHint;
  final String onWallHintTouch;
  final String compassShort;
  final String levelN;
  String levelFor(String n) => levelN.replaceAll('{n}', n);

  /// The 3D step for a flat in a block, and the most of one thing on a building.
  final String blockTitle;
  final String blockNote;
  final String limitN;
  String limitFor(String n) => limitN.replaceAll('{n}', n);

  /// Why nothing went on the roof: too near another thing, or no room left.
  final String roofTooClose;
  final String roofFull;

  /// A flat in a block: where it is, and the yard or garden that goes with it.
  final String blockFloorsQ;
  final String flatFloorQ;

  /// Where floors are numbered otherwise (ground floor 1, numbers left out): how they are
  /// numbered there, and that we ask the real level all the same.
  final String floorRuleGroundOne;
  String floorRuleGroundOneFor(String country) => floorRuleGroundOne.replaceAll('{country}', country);
  final String floorRuleGroundZero;
  String floorRuleGroundZeroFor(String country) => floorRuleGroundZero.replaceAll('{country}', country);
  final String floorRuleSkips;
  String floorRuleSkipsFor(String list) => floorRuleSkips.replaceAll('{list}', list);
  final String floorRuleCount;
  String floorRuleCountFor(String label, String real) =>
      floorRuleCount.replaceAll('{label}', label).replaceAll('{real}', real);
  final String flatFloorTooHigh;
  final String flatWhereLabel;

  /// Before the flat is marked: a rough rectangle is enough (round blocks, odd shapes).
  /// Turning the picture to reach a flat on another side of the block (Gál Timea, 2026-12-05).
  final String flatTurnNote;
  final String flatSizesFirst;
  final String flatTooTall;
  final String flatApproxNote;

  /// Coming later: flats of other shapes (round, half-round …), beside [comingSoon].
  final String flatShapesSoon;
  final String flatTool;
  final String flatHint;
  final String flatHintTouch;

  /// The flat questions one part after the other: floors, its sizes A, B, C, the check.
  final String groundFloor;
  final String floorN;
  String floorFor(String n) => floorN.replaceAll('{n}', n);
  final String flatLengthA;
  final String flatWidthB;
  final String flatHeightC;
  final String flatWindowsTitle;
  final String windowSizeLabel;
  final String windowSizeFirst;
  final String windowRow;
  final String flatHasBalcony;
  final String flatBalconyQ;
  final String balconyOne;
  final String balconyTwo;
  final String flatCornerNote;
  final String balconySideHint;
  final String balconySideHintTouch;
  final String balconyLengthLabel;
  final String yardNoneOrShared;
  final String yardOnlyOwnNote;

  /// What a part of the flat questions still needs before going on.
  final String needFloors;

  /// The step about new things cannot go on until the person's own building is chosen.
  final String needMainBuilding;
  final String needFlat;

  /// A flat less than 2 m long or wide is not taken.
  final String flatTooSmall;
  final String needWindow;
  final String needYardAnswer;
  final String needYard;
  String windowRowFor(String n, String size) => windowRow.replaceAll('{n}', n).replaceAll('{size}', size);
  final String flatSummaryTitle;
  final String flatSummaryFix;
  final String summaryBlock;
  String summaryBlockFor(String n) => summaryBlock.replaceAll('{n}', n);
  final String flatArea;
  String flatAreaFor(String area) => flatArea.replaceAll('{area}', area);
  String flatSmallAskFor(String area) => flatSmallAsk.replaceAll('{area}', area);
  String wallHeightMapNoteFor(String h) => wallHeightMapNote.replaceAll('{h}', h);
  String flatBalconyNFor(int n) => flatBalconyN.replaceAll('{n}', '$n');
  final String flatWindowsTool;
  final String flatWindowsHint;
  final String flatWindowsHintTouch;

  /// Why a tap put no window on the flat: too big for its side, or it would cover another.
  final String windowTooBig;
  final String windowNoRoom;
  final String flatWindowsCount;
  String flatWindowsCountFor(String n) => flatWindowsCount.replaceAll('{n}', n);
  final String yardLengthLabel;
  final String yardDragHint;
  final String yardQ;
  final String yardShared;
  final String yardOwn;
  final String yardTool;
  final String yardHint;
  final String yardHintTouch;
  final String newDrawDone;
  final String newRotate;
  final String newRoadPushed;
  final String newDrawArea;
  final String newUseQ;
  final String newUseNo;
  final String newUseUnsure;
  final String zoneRoofFront;
  final String zoneRoofBack;
  final String zoneRoofLeft;
  final String zoneRoofRight;
  final String zoneFrontYard;
  final String zoneBackYard;
  final String markOnMap;
  final String whyLabel;
  final String peopleTitle;
  final String notePeople;

  /// Above 20 people (KAN-341, Gál Timea, 2026-12-15).
  final String peopleManyWarn;

  /// The minus and plus buttons of the number of people, for screen readers.
  final String peopleFewer;
  final String peopleMore;

  /// The short label on the left of the people row (sketch 9, Gál Timea, 2026-12-20).
  final String peopleRow;
  final String matLabel;
  final String matHint;
  final String matBrick;
  final String matConcrete;
  final String matWood;
  final String matStone;
  final String bottleSizeQ;
  final String bottleSizeNote;

  /// "1.200" typed: the dot is a decimal mark, so this is 1.2; maybe 1200 was meant.
  final String numberMaybeGrouped;

  /// With litres: the bottle's size, or the gas put in; and why we ask.
  final String bottleLitresQ;
  final String bottleLitresBottle;
  final String bottleLitresGas;
  final String bottleLitresWhy;

  /// Firewood units (m³ stacked / loose / solid, 100 kg) and what loose and solid mean.
  final String woodUnitStacked;
  final String woodUnitLoose;
  final String woodUnitSolid;
  final String woodUnitQuintal;
  final String woodLooseNote;
  final String woodSolidNote;
  final String animCrops;
  final String animKindsQ;
  final String animCattle;
  final String animPigs;
  final String animPoultry;
  final String animHorses;
  final String animSheep;
  final String animalsNote;
  final String foodWasteQ;
  final String cropsQ;
  final String cropMaize;
  final String cropWheat;
  final String cropSunflower;
  final String cropRapeseed;
  final String cropVineyard;
  final String cropsNote;
  final String keepNotWanted;
  final String thingChimney;
  final String thingWindow;
  final String keepSizeQ;

  /// Under the window's size while it is not given.
  final String keepGiveSize;
  final String keepRestNote;
  final String widthLabel;
  final String heightLabel;
  final String whyReach;
  final String whyRules;
  final String dirFront;
  final String fuelsHint;
  final String navInstallers;
  final String navInstallersShort;
  final String installersCategory;
  final String installersCategoryCount;
  final String regionCounty;
  final String regionState;
  final String regionLand;
  final String regionProvince;
  final String regionRegion;
  final String regionCanton;
  final String regionDistrict;
  final String regionMunicipality;
  final String regionPrefecture;
  final String installersResults;
  final String installersNone;
  final String installersEmpty;
  final String installersWholeCountry;
  final String installersCall;
  final String installersCopy;
  final String installersCopied;
  final String sysRooftopPv;
  final String sysPlugInPv;
  final String sysBattery;
  final String sysSolarWaterHeater;
  final String sysAirHeatPump;
  final String sysGroundHeatPump;
  final String sysSmallWind;
  final String sysMicroHydro;
  final String sysLogBoiler;
  final String sysPelletBoiler;
  final String sysBiogas;
  final String roofSumFromDrawing;
  final String roofSumShape;
  final String roofSumRidge;
  final String roofSumPanels;
  final String roofSumUsable;
  final String roofSumWays;
  final String roofSumFlatPanels;
  final String roofSumNote;
  final String roofSumFix;
  final String roofSumNoPanels;
  final String gardenFromPlot;
  final String gardenFreeQ;
  final String gardenFreeAll;
  final String gardenFreePart;
  final String gardenFreeNone;
  final String gardenDrawButton;
  final String gardenDrawAgain;
  final String gardenDrawn;
  final String gardenDrawTitle;
  final String gardenDrawNote;
  final String gardenDrawClear;
  final String homeNotOnMap;
  final String homeDrawnTitle;
  final String homeNearest;
  final String homeRoad;
  final String homeAddPart;
  final String homePartApart;
  final String homeSizeApart;
  final String homeCover;
  final String homeCoverBlock;
  final String heightTooLow;
  final String homeBuiltQ;
  final String homeBuiltYes;
  final String homeBuiltNo;
  final String homePlannedTitle;
  final String homePlannedText;
  final String homeCoverOff;
  final String homeCoverTree;
  final String homeOnRoad;
  final String homeRoadOk;
  final String landElsewhereSoon;

  /// "Hi, Ada" in the current language.
  String greet(String name) => greeting.replaceAll('{name}', name);

  /// "Step 3 of 14"
  String stepNumberFor(int n) => stepNumber.replaceAll('{n}', '$n');

  // Measures arrive as finished text ("60 m²", "650 sq ft"): see core/units/units.dart.

  /// "Worked out from your drawing: 50 cm stays free along the edges, 1 m round …"
  String roofSumNoteFor(String edge, String clear) => roofSumNote.replaceAll('{edge}', edge).replaceAll('{clear}', clear);

  /// "Your garden or yard is about 600 m²: your plot (800 m²) less the house (200 m²)."
  String gardenFromPlotFor(String garden, String plot, String house) =>
      gardenFromPlot.replaceAll('{garden}', garden).replaceAll('{plot}', plot).replaceAll('{house}', house);

  /// "Free: about 120 m²"
  String gardenDrawnFor(String area) => gardenDrawn.replaceAll('{area}', area);

  /// "about 60 m²"
  String aboutM2For(String area) => aboutM2.replaceAll('{area}', area);

  /// "Drawn area: about 60 m²"
  String newDrawAreaFor(String area) => newDrawArea.replaceAll('{area}', area);

  /// "Small, like a garage roof (about 20 m²)"
  String landSmallFor(String area) => landSmall.replaceAll('{area}', area);

  /// "Small (1–2 m wide)", "Large (3 m or more)"
  String balconySmallFor(String size) => balconySmall.replaceAll('{size}', size);
  String balconyLargeFor(String size) => balconyLarge.replaceAll('{size}', size);

  /// "Low (under 5 m)", "Medium (5–10 m)", "Tall (over 10 m)"
  String treeLowFor(String size) => treeLow.replaceAll('{size}', size);
  String treeMediumFor(String size) => treeMedium.replaceAll('{size}', size);
  String treeTallFor(String size) => treeTall.replaceAll('{size}', size);

  /// "Thin, up to 5 cm", "Medium, 5–10 cm", "Thick, 10 cm or more"
  String insThinFor(String size) => insThin.replaceAll('{size}', size);
  String insMediumFor(String size) => insMedium.replaceAll('{size}', size);
  String insThickFor(String size) => insThick.replaceAll('{size}', size);

  /// "How much does 1 m³ of firewood cost?"
  String woodPriceQFor(String amount) => woodPriceQ.replaceAll('{amount}', amount);

  /// "A rough number helps a lot, for example “about 8 m³”."
  String unsureAmountFor(String amount) => unsureAmount.replaceAll('{amount}', amount);

  /// "As written on it, e.g. 26 L or 11 kg."
  String bottleSizeNoteFor(String a, String b) => bottleSizeNote.replaceAll('{a}', a).replaceAll('{b}', b);

  /// "Your assessment was started in Metric (m, km, °C). …"
  String unitsChangeBodyFor(String units) => unitsChangeBody.replaceAll('{units}', units);

  /// "bag (15 kg)"
  String pelletUnitBagFor(String size) => pelletUnitBag.replaceAll('{size}', size);

  /// "Less than 50 kWh a month is very little for a home. Did you really mean 2 kWh?"
  String elecTooLowFor(String value) => elecTooLow.replaceAll('{value}', value);

  /// "Did you mean 1,2? If you meant 1200, type 1200."
  String numberMaybeGroupedFor(String decimal, String whole) =>
      numberMaybeGrouped.replaceAll('{decimal}', decimal).replaceAll('{whole}', whole);

  /// "We found a river about 350 m from your place. …"
  String riverFoundFor(String distance) => riverFound.replaceAll('{dist}', distance);

  /// "The wind here is about 4.2 m/s at 20 m height. …"
  String windFoundFor(String speed, String height) =>
      windFound.replaceAll('{speed}', speed).replaceAll('{height}', height);

  /// "No river within 2 km of this spot. …"
  String noHydroDataHereFor(String distance, {bool touch = false}) =>
      (touch ? noHydroDataHereTouch : noHydroDataHere).replaceAll('{dist}', distance);

  /// "Wind is coming soon."
  String comingSoonFor(String resource) => comingSoonMessage.replaceAll('{resource}', resource);

  /// "Showing Romania from your profile. …"
  String mapCountryHintFor(String country, {bool touch = false}) =>
      (touch ? mapCountryHintTouch : mapCountryHint).replaceAll('{country}', country);

  /// "at 100 m"
  String atHeightFor(String height) => atHeight.replaceAll('{height}', height);

  /// "Mean wind speed at 100 m · m/s"
  String legendWindSpeedFor(String height, String unit) =>
      legendWindSpeed.replaceAll('{height}', height).replaceAll('{unit}', unit);

  /// "Wind power density at 100 m · W/m²"
  String legendPowerDensityFor(String height) => legendPowerDensity.replaceAll('{height}', height);

  /// "Available river flow · m³/s", "Hydraulic head per river reach · m"
  String legendRiverFlowFor(String unit) => legendRiverFlow.replaceAll('{unit}', unit);
  String legendHeadFor(String unit) => legendHead.replaceAll('{unit}', unit);

  /// "Geothermal (ground) temperature near the surface · °C"
  String legendGroundTempFor(String unit) => legendGroundTemp.replaceAll('{unit}', unit);

  /// "Biomass … within 25 km · …"
  String legendBioResourceFor(String distance) => legendBioResource.replaceAll('{dist}', distance);
  String legendBioEnergyFor(String distance) => legendBioEnergy.replaceAll('{dist}', distance);

  /// "River reach 0.4 km away"
  String riverAwayFor(String distance) => riverAway.replaceAll('{dist}', distance);

  /// "10% of the mean flow stays in the river for nature."
  String ecologicalFlowNoteFor(int percent) => ecologicalFlowNote.replaceAll('{percent}', '$percent');

  /// "Temperature at 2 km depth"
  String depthTempTitleFor(String depth) => depthTempTitle.replaceAll('{depth}', depth);

  /// "Estimated temperature at 2 km depth · °C"
  String legendDepthTempFor(String depth, String unit) =>
      legendDepthTemp.replaceAll('{depth}', depth).replaceAll('{unit}', unit);

  /// "Temperature at depth = ground temperature + heat flow ÷ 2.5 W/m·K × depth: …"
  String depthEstimateNoteFor(String conductivity) => depthEstimateNote.replaceAll('{k}', conductivity);

  /// "within 25 km, per year"
  String withinRadiusFor(String distance) => withinRadius.replaceAll('{dist}', distance);

  /// "≈ 59,400 family homes heated for a year"
  String homesHeatedFor(String n) => homesHeated.replaceAll('{n}', n);

  /// "Results: 3" above the installers list.
  String installersResultsFor(int n) => installersResults.replaceAll('{n}', '$n');

  /// "Category (2)" on the phone's category list when more than one is ticked.
  String installersCategoryCountFor(int n) => installersCategoryCount.replaceAll('{n}', '$n');
}
