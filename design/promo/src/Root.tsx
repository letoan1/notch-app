import { Composition } from 'remotion';
import { RecordedFilmComposition } from './RecordedFilm';
import { StudioFilmCompositions } from './RoostStudioFilm';
import { Promo, DURATION, FPS } from './Promo';
import { RealPromo, DURATION as REAL_DURATION } from './Real';
import { GuideCutCompositions } from './GuideCut';
import { OneShotCompositions } from './OneShot';
import { ExplodedCompositions } from './Exploded';
import { AnatomyCompositions } from './Anatomy';
import { GateCompositions } from './Gate';
import { VersusCompositions } from './Versus';
import { SoloCompositions } from './Solo';

// Hai khung: 9:16 (TikTok, Reels, Shorts) và 4:5 (Threads, Facebook, Instagram, Reddit).
export const Root = () => (
  <>
    <RecordedFilmComposition />
    <StudioFilmCompositions />
    <GuideCutCompositions />
    <OneShotCompositions />
    <ExplodedCompositions />
    <AnatomyCompositions />
    <GateCompositions />
    <VersusCompositions />
    <SoloCompositions />
    <Composition id="Promo916" component={Promo} durationInFrames={DURATION} fps={FPS} width={1080} height={1920} defaultProps={{ tall: true }} />
    <Composition id="Promo45" component={Promo} durationInFrames={DURATION} fps={FPS} width={1080} height={1350} defaultProps={{ tall: false }} />
    <Composition id="Real916" component={RealPromo} durationInFrames={REAL_DURATION} fps={FPS} width={1080} height={1920} />
    <Composition id="Real169" component={RealPromo} durationInFrames={REAL_DURATION} fps={FPS} width={1920} height={1080} />
  </>
);
