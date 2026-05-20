module Etna.Gens.Falsify where

import qualified Data.ByteString          as BS
import           Data.List.NonEmpty       (NonEmpty(..))
import           Data.Word                (Word8)
import qualified Test.Falsify.Generator   as F
import qualified Test.Falsify.Range       as FR

import Etna.Properties (LoneQuoteArgs(..), RecordsArgs(..),
                        CustomDelimArgs(..))

ne :: [a] -> NonEmpty a
ne []     = error "Etna.Gens.Falsify.ne: empty list"
ne (x:xs) = x :| xs

-- | Pick a Word8 from a frequency-weighted byte pool. Falsify lacks a
-- direct frequency combinator, so we inflate each tag's slot count and
-- draw uniformly via 'F.elem'.
freqByte :: [(Int, Word8)] -> F.Gen Word8
freqByte weighted =
  F.elem (ne (concatMap (\(w, b) -> replicate w b) weighted))

-- | Library-faithful CSV byte stream. Random-length printable ASCII
-- mixed with CSV-special chars (quote, comma, CR, LF) at higher
-- frequency than uniform so the lone-quote pathology surfaces on
-- shorter shrinks. Falsify's `F.elem` is uniform over the list, so we
-- duplicate special bytes to weight them.
gen_escaped_field_handles_lone_quote :: F.Gen LoneQuoteArgs
gen_escaped_field_handles_lone_quote = do
  let printableBytes = [0x20 .. 0x7E]
      -- Heavily weight CSV-specials so the bug-trigger paths get
      -- exercised. Quote alone gets ~30% of the byte mass.
      pool = concat
        [ replicate 1 b | b <- printableBytes ]
        ++ replicate 40 (0x22 :: Word8)   -- '"'
        ++ replicate 8  (0x2C :: Word8)   -- ','
        ++ replicate 4  (0x0A :: Word8)   -- '\n'
        ++ replicate 4  (0x0D :: Word8)   -- '\r'
  bytes <- F.list (FR.between (0 :: Word, 24)) (F.elem (ne pool))
  pure (LoneQuoteArgs (BS.pack bytes))

gen_foldr_skips_conversion_errors :: F.Gen RecordsArgs
gen_foldr_skips_conversion_errors = RecordsArgs <$> genItems

gen_foldl_skips_conversion_errors :: F.Gen RecordsArgs
gen_foldl_skips_conversion_errors = RecordsArgs <$> genItems

genItems :: F.Gen [Either String Int]
genItems = F.list (FR.between (1 :: Word, 20)) genItem
  where
    genItem :: F.Gen (Either String Int)
    genItem = do
      -- 1 / 4 chance of a Left, 3 / 4 of a Right.
      bit <- F.inRange (FR.between (0 :: Int, 3))
      if bit == 0
        then Left  <$> F.elem (ne
                [ "parse error", "type error", "boom"
                , "expected Int", "no parse", "conversion failed"
                ])
        else Right <$> F.inRange (FR.between (minBound :: Int, maxBound))

gen_custom_delim_escaped :: F.Gen CustomDelimArgs
gen_custom_delim_escaped = do
  -- Wider valid-delim coverage (validDelimByte permits these).
  delim <- F.elem (ne (map fromIntegral
    [0x09, 0x20, 0x21, 0x23, 0x24, 0x25, 0x26,
     0x2A, 0x2B, 0x2D, 0x2E, 0x2F, 0x3A, 0x3B,
     0x3C, 0x3D, 0x3E, 0x3F, 0x40, 0x5B, 0x5C,
     0x5D, 0x5E, 0x5F, 0x60, 0x7B, 0x7C, 0x7D,
     0x7E] :: [Word8]))
  fields <- F.list (FR.between (1 :: Word, 10)) (genField delim)
  pure (CustomDelimArgs delim fields)
  where
    genField :: Word8 -> F.Gen BS.ByteString
    genField delim = do
      -- Field byte pool: printable ASCII (uniform) plus the chosen
      -- delimiter at higher weight so escape paths are exercised.
      let pool = concat
            [ [b] | b <- [0x20 .. 0x7E] ]
            ++ replicate 6 delim
      bytes <- F.list (FR.between (0 :: Word, 12)) (F.elem (ne pool))
      pure (BS.pack bytes)
