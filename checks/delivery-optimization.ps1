# Delivery Optimization keeps update pieces to share with other PCs.
Register-SwCheck @{
    Id       = 'delivery-optimization'
    Name     = 'Empty the Delivery Optimization cache'
    Impact   = 'Small'
    Kind     = 'OneWay'
    Why      = 'Delivery Optimization keeps pieces of Windows and Store updates so it can share them with other PCs. Windows clears it slowly by itself; emptying it is safe.'
    Tradeoff = 'Nothing for you. Other PCs on your network may download a little more from the internet.'
    Test     = {
        param($Facts)
        $s = $Facts.DeliveryCache.Size
        if ($s -lt 500MB) { return New-SwResult -Status Ok -Summary ('The Delivery Optimization cache uses {0}.' -f (Format-SwSize $s)) }
        return New-SwResult -Status Optional -Summary ('The Delivery Optimization cache uses {0}.' -f (Format-SwSize $s))
    }
    Apply    = {
        param($Facts, $Selected)
        $before = $Facts.DeliveryCache.Size
        Clear-SwDeliveryOptimization
        return [pscustomobject]@{ Freed = $before }
    }
}
