{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE MultiParamTypeClasses #-}

module Etna.Gens.SmallCheck where

import qualified Data.ByteString             as BS
import           Data.Word                   (Word8)
import qualified Test.SmallCheck.Series      as SC

import Etna.Properties (LoneQuoteArgs(..), RecordsArgs(..),
                        CustomDelimArgs(..))

-- | Depth-paced byte pool. SmallCheck enumerates exhaustively, so the
-- pool size grows with depth but stays bounded so the search space
-- stays tractable. Bytes mix CSV-specials with common ASCII letters
-- and digits.
pickByte :: Monad m => SC.Series m Word8
pickByte = SC.generate (\d -> take (max 1 (min (d + 1) 6))
                                   [ 0x22, 0x61, 0x2C, 0x0A, 0x0D, 0x62 ])

series_escaped_field_handles_lone_quote :: Monad m => SC.Series m LoneQuoteArgs
series_escaped_field_handles_lone_quote = do
  len <- SC.generate (\d -> [0 .. min (d + 1) 4])
  bytes <- replicateA len pickByte
  pure (LoneQuoteArgs (BS.pack bytes))

series_foldr_skips_conversion_errors :: Monad m => SC.Series m RecordsArgs
series_foldr_skips_conversion_errors = RecordsArgs <$> seriesItems

series_foldl_skips_conversion_errors :: Monad m => SC.Series m RecordsArgs
series_foldl_skips_conversion_errors = RecordsArgs <$> seriesItems

-- For the fold variants the bug only requires Left ; Right ... patterns;
-- a 4-long list at depth 5 already covers `Left, Right 0, Right 1, ...`
-- arrangements with widely-mixed Int values.
seriesItems :: Monad m => SC.Series m [Either String Int]
seriesItems = do
  len <- SC.generate (\d -> [1 .. min (d + 1) 4])
  replicateA len item
  where
    item :: Monad m => SC.Series m (Either String Int)
    item = do
      side <- SC.generate (\_ -> [0 :: Int, 1, 1])  -- bias toward Right
      if side == 0
        then Left <$> SC.generate (\_ -> ["e1", "e2", "boom"])
        else Right <$> SC.generate (\d -> [0 .. min (d + 1) 5])

-- Custom-delim: enumerate a wider delimiter set than the previous
-- two-byte version so the escape bug surfaces on more delimiter shapes.
-- Field length and pool stay tight to keep the depth-bounded
-- enumeration tractable.
series_custom_delim_escaped :: Monad m => SC.Series m CustomDelimArgs
series_custom_delim_escaped = do
  delim <- SC.generate (\_ -> [0x3B :: Word8, 0x09, 0x7C, 0x3A, 0x21])
  nFields <- SC.generate (\d -> [1 .. min (d + 1) 2])
  fields <- replicateA nFields (genField delim)
  pure (CustomDelimArgs delim fields)
  where
    genField :: Monad m => Word8 -> SC.Series m BS.ByteString
    genField delim = do
      flen <- SC.generate (\d -> [0 .. min (d + 1) 3])
      bytes <- replicateA flen
                 (SC.generate (\_ -> [delim, 0x61, 0x62]))
      pure (BS.pack bytes)

replicateA :: Applicative f => Int -> f a -> f [a]
replicateA 0 _ = pure []
replicateA n f = (:) <$> f <*> replicateA (n - 1) f
