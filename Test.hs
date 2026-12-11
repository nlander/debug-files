module Test where

import Data.Maybe (mapMaybe)
import Data.Function ((&))
import qualified Test.Tasty as Test
import Test.Tasty (TestTree, testGroup)
import qualified Test.Tasty.Runners as Runners
import qualified Test.Tasty.Options as Options
import qualified Test.Tasty.HUnit as Unit
import Test.Tasty.HUnit ((@?=))
import Streamly.Data.Stream (Stream)
import qualified Streamly.Data.Stream as Stream
import qualified Streamly.Data.Fold as Fold
import qualified Streamly.System.Command as Command
import Streamly.Internal.FileSystem.Path (Path)
import qualified Streamly.Internal.FileSystem.Path as Path
import qualified Streamly.Internal.Unicode.Parser as Unicode

import qualified Elodie.Test.Utils as Utils
import Main

tests :: TestTree
tests = testGroup "DebugFiles"
  [ Unit.testCase "fileNames" $ do
      fileNameStrings <-
        ["directorioPrueba"]
          & Stream.fromList
          & getFilePaths
          & fileNames
      fileNameStrings @?= ["directorioPrueba/prueba.txt","directorioPrueba/prueba","directorioPrueba/dirPrueba/p","directorioPrueba/dirPrueba/p.txt"]
  -- , Unit.testCase "fileContents" $ do
  ]

fileNames :: Stream IO Path -> IO [String]
fileNames = Stream.fold Fold.toList . fmap Path.toString

runTest :: String -> IO ()
runTest = Utils.runTest tests
