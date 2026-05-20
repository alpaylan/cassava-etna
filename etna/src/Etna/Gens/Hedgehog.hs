module Etna.Gens.Hedgehog where

import qualified Data.ByteString as BS
import           Data.Word       (Word8)
import           Hedgehog        (Gen)
import qualified Hedgehog.Gen    as Gen
import qualified Hedgehog.Range  as Range

import Etna.Properties (LoneQuoteArgs(..), RecordsArgs(..),
                        CustomDelimArgs(..))

-- | Library-faithful CSV byte stream. Random length 0-24 of printable
-- ASCII with CSV-special chars sprinkled in at low frequency, so the
-- lone-quote pathology is reachable without hand-crafted bug bait.
gen_escaped_field_handles_lone_quote :: Gen LoneQuoteArgs
gen_escaped_field_handles_lone_quote = do
  bytes <- Gen.list (Range.linear 0 24) $ Gen.frequency
              [ (16, Gen.word8 (Range.linear 0x20 0x7E))
              , (3, pure (0x22 :: Word8))   -- '"'
              , (2, pure (0x2C :: Word8))   -- ','
              , (1, pure (0x0A :: Word8))   -- '\n'
              , (1, pure (0x0D :: Word8))   -- '\r'
              ]
  pure (LoneQuoteArgs (BS.pack bytes))

gen_foldr_skips_conversion_errors :: Gen RecordsArgs
gen_foldr_skips_conversion_errors = RecordsArgs <$> genItems

gen_foldl_skips_conversion_errors :: Gen RecordsArgs
gen_foldl_skips_conversion_errors = RecordsArgs <$> genItems

genItems :: Gen [Either String Int]
genItems = Gen.list (Range.linear 1 20) $ Gen.frequency
  [ (1, Left  <$> Gen.element
          [ "parse error", "type error", "boom"
          , "expected Int", "no parse", "conversion failed"
          ])
  , (3, Right <$> Gen.int (Range.linearBounded))
  ]

gen_custom_delim_escaped :: Gen CustomDelimArgs
gen_custom_delim_escaped = do
  delim <- Gen.element
    (map fromIntegral [0x09, 0x20, 0x21, 0x23, 0x24, 0x25, 0x26,
                       0x2A, 0x2B, 0x2D, 0x2E, 0x2F, 0x3A, 0x3B,
                       0x3C, 0x3D, 0x3E, 0x3F, 0x40, 0x5B, 0x5C,
                       0x5D, 0x5E, 0x5F, 0x60, 0x7B, 0x7C, 0x7D,
                       0x7E] :: [Word8])
  fields <- Gen.list (Range.linear 1 10) (genField delim)
  pure (CustomDelimArgs delim fields)
  where
    genField :: Word8 -> Gen BS.ByteString
    genField delim = do
      bytes <- Gen.list (Range.linear 0 12) $ Gen.frequency
        [ (10, Gen.word8 (Range.linear 0x20 0x7E))
        , (4, pure delim)
        ]
      pure (BS.pack bytes)
