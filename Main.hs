module Main where

import Data.Char (isSpace)
import Data.Function ((&))
import Data.Functor ((<&>))
import Data.List (dropWhileEnd)
import Data.Word (Word8)
import qualified Streamly.Data.Stream as Stream
import Streamly.Data.Stream (Stream)
import qualified Streamly.Data.Fold as Fold
import qualified Streamly.Data.Unfold as Unfold
import Streamly.Data.Unfold (Unfold)
import qualified Streamly.Internal.FileSystem.FileIO as File
import Streamly.Internal.FileSystem.Path (Path)
import qualified Streamly.Internal.FileSystem.DirIO as Dir
import System.Directory (doesDirectoryExist)
import qualified Streamly.Internal.FileSystem.Path as Path
import qualified Streamly.Unicode.Stream as Unicode
import qualified Streamly.Internal.Unicode.Stream as Unicode
import qualified Streamly.System.Command as Command
import System.Directory (setCurrentDirectory)
import System.Environment (lookupEnv, getArgs)

main :: IO ()
main = do
  args <- getArgs
  initDebug
  debugStream ("--include-buffer" `elem` args)
    & Command.pipeBytes "wl-copy"
    & Stream.fold Fold.drain
  where
    initDebug :: IO ()
    initDebug = do
      mDebugDir <- lookupEnv "BUILD_WORKING_DIRECTORY"
      case mDebugDir of
        Just debugDir -> setCurrentDirectory debugDir
        Nothing       -> do
          paneDir <- Command.toBytes "tmux display-message -p '#{pane_current_path}'"
                       & Unicode.decodeUtf8
                       & Stream.fold Fold.toList
                       <&> dropWhileEnd isSpace
          setCurrentDirectory paneDir
    debugStream :: Bool -> Stream IO Word8
    debugStream True = fileDebugStream
      `Stream.append` tmuxBufferDebugStream
    debugStream False = fileDebugStream
    tmuxBufferDebugStream :: Stream IO Word8
    tmuxBufferDebugStream = beforeBuffer
      `Stream.append` Command.toBytes "tmux show-buffer"
      `Stream.append` afterBuffer
      where
        beforeBuffer :: Stream IO Word8
        beforeBuffer = "### Tmux Clipboard Buffer\n```text\n"
                         & Stream.fromList
                         & Unicode.encodeUtf8
        afterBuffer :: Stream IO Word8
        afterBuffer = "\n```\n"
                        & Stream.fromList
                        & Unicode.encodeUtf8
    fileDebugStream :: Stream IO Word8
    fileDebugStream = Stream.concatMap formatForDebug files
    fileNames :: Stream IO Word8
    fileNames = Stream.concatMap (Unicode.encodeUtf8 . Stream.fromList) $ Stream.intersperse "\n" $ fmap Path.toString files
    files :: Stream IO Path
    files = File.read (Path.fromString_ ".debug-files")
              & Unicode.decodeUtf8
              & Unicode.lines Fold.toList
              & Stream.filter checkComment
              & Stream.mapMaybe Path.fromString
              & Stream.unfoldEach expandDirectories
    checkComment :: String -> Bool
    checkComment ""      = False
    checkComment ('#':_) = False
    checkComment _       = True
    expandDirectories :: Unfold IO Path Path
    expandDirectories =
      Unfold.lmapM expandDirectory Unfold.fromStream
    expandDirectory :: Path -> IO (Stream IO Path)
    expandDirectory path = doesDirectoryExist (Path.toString path) >>=
      \dirExists -> if dirExists
        then pure $ Dir.read path
                      & fmap (Path.join path)
                      & Stream.unfoldEach expandDirectories
        else pure $ Stream.fromPure path
    formatForDebug :: Path -> Stream IO Word8
    formatForDebug fileName = beforeContents
      `Stream.append` File.read fileName
      `Stream.append` afterContents
      where
        beforeContents :: Stream IO Word8
        beforeContents = "### "
          ++ Path.toString fileName
          ++ "\n```"
          ++ debugHeaderLanguage
          ++ "\n"
          & Stream.fromList
          & Unicode.encodeUtf8
        afterContents :: Stream IO Word8
        afterContents = "\n```\n"
                          & Stream.fromList
                          & Unicode.encodeUtf8
        debugHeaderLanguage :: String
        debugHeaderLanguage = case fileExtension of
          "hs"    -> "haskell"
          "bzl"   -> "starlark"
          "bazel" -> "starlark"
          ext     -> ext
        fileExtension :: String
        fileExtension = case Path.splitExtension fileName of
          Nothing -> ""
          Just (_, ext) -> drop 1 $ Path.toString ext
