module Etna.Gens.QuickCheck where

import qualified Data.ByteString as BS
import           Data.Word       (Word8)
import qualified Test.QuickCheck as QC

import Etna.Properties (LoneQuoteArgs(..), RecordsArgs(..),
                        CustomDelimArgs(..))

-- | Library-faithful CSV byte stream: random-length ASCII payload with
-- CSV-special chars sprinkled at low frequency. Wide enough to find
-- quote-pathology unbalanced inputs probabilistically rather than
-- relying on hand-crafted bug bait.
gen_escaped_field_handles_lone_quote :: QC.Gen LoneQuoteArgs
gen_escaped_field_handles_lone_quote = do
  len <- QC.choose (0, 24)
  bytes <- QC.vectorOf len $ QC.frequency
              -- Bulk: printable ASCII letters, digits, punctuation.
              [ (16, QC.choose (0x20, 0x7E))
              -- CSV-special chars sprinkled at low frequency.
              , (3, pure (0x22 :: Word8))   -- '"'
              , (2, pure (0x2C :: Word8))   -- ','
              , (1, pure (0x0A :: Word8))   -- '\n'
              , (1, pure (0x0D :: Word8))   -- '\r'
              ]
  pure (LoneQuoteArgs (BS.pack bytes))

gen_foldr_skips_conversion_errors :: QC.Gen RecordsArgs
gen_foldr_skips_conversion_errors = RecordsArgs <$> genItems

gen_foldl_skips_conversion_errors :: QC.Gen RecordsArgs
gen_foldl_skips_conversion_errors = RecordsArgs <$> genItems

genItems :: QC.Gen [Either String Int]
genItems = do
  n <- QC.choose (1, 20)
  QC.vectorOf n $ QC.frequency
    [ (1, Left  <$> QC.elements
            [ "parse error", "type error", "boom"
            , "expected Int", "no parse", "conversion failed"
            ])
    , (3, Right <$> QC.choose (minBound :: Int, maxBound :: Int))
    ]

gen_custom_delim_escaped :: QC.Gen CustomDelimArgs
gen_custom_delim_escaped = do
  -- Allowed alt delimiters from validDelimByte: tab, semicolon, pipe,
  -- colon, plus a few less-common single-char ASCII picks. Property
  -- still discards unsupported bytes if any slip in.
  delim <- QC.elements
    (map fromIntegral [0x09, 0x20, 0x21, 0x23, 0x24, 0x25, 0x26,
                       0x2A, 0x2B, 0x2D, 0x2E, 0x2F, 0x3A, 0x3B,
                       0x3C, 0x3D, 0x3E, 0x3F, 0x40, 0x5B, 0x5C,
                       0x5D, 0x5E, 0x5F, 0x60, 0x7B, 0x7C, 0x7D,
                       0x7E] :: [Word8])
  nFields <- QC.choose (1, 10)
  fields <- QC.vectorOf nFields (genField delim)
  pure (CustomDelimArgs delim fields)
  where
    genField :: Word8 -> QC.Gen BS.ByteString
    genField delim = do
      flen <- QC.choose (0, 12)
      bytes <- QC.vectorOf flen $ QC.frequency
        -- Library-faithful: any printable ASCII byte, with the chosen
        -- delimiter mixed in often enough to surface the escape bug.
        [ (10, QC.choose (0x20, 0x7E))
        , (4, pure delim)
        ]
      pure (BS.pack bytes)
