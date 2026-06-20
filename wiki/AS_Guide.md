# AS_Guide

## 文档信息
- **来源**: 群晖官方文档
- **提取时间**: 2026-06-20 22:15:19

## 内容摘要
> Synology Audio Station Lyrics Module Development Guide
> 
> 
> 
> 
>           Synology Audio Station
>    Lyrics Module Development Guide
> 
> 
> 
> 
> 2013-01-11
> 
> 
> 
> 2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.
> 
>                                                          1
> Synology Audio Station Lyrics Module Development Guide
> 
> 
>                                        United States and other          modification, extension, or
>                                        countries.                       addition to this warranty.
> 
>                                        Marvell is registered            Some states do not allow the
> Synology Inc.                          trademarks of Marvell            exclusion or limitation of
>                                        Semiconductor, Inc. or its       implied warranties or liability
> ® 2013 Synology Inc.                   subsidiaries in the United       for incidental or consequential
>                                        States and other countries.      damages, so the above
> All rights reserved.                                                    limitation or exclusion may not
>                                        Freescale is registered          apply to you. This warranty
> No part of this publication may        trademarks of Freescale          gives you specific legal rights,
> be reproduced, stored in a             Semiconductor, Inc. or its       and you may also have other
> retrieval system, or transmitted,      subsidiaries in the United       rights which vary from state to
> in any form or by any means,           States and other countries.      state.
> mechanical, electronic,
> photocopying, recording, or            Other products and company
> otherwise, without prior written       names mentioned herein are
> permission of Synology Inc.,           trademarks of their respective
> with the following exceptions:         holders.
> Any person is hereby
> authorized to store                    Even though Synology has
> documentation on a single              reviewed this document,
> computer for personal use only         SYNOLOGY MAKES NO
> and to print copies of                 WARRANTY OR
> documentation for personal             REPRESENTATION, EITHER
> use provided that the                  EXPRESS OR IMPLIED,
> documentation contains                 WITH RESPECT TO THIS
> Synology’s copyright notice.           DOCUMENT, ITS QUALITY,
>                                        ACCURACY,
> The Synology logo is a                 MERCHANTABILITY, OR
> trademark of Synology Inc.             FITNESS FOR A
>                                        PARTICULAR PURPOSE. AS
> No licenses, express or implied,       A RESULT, THIS DOCUMENT
> are granted with respect to any        IS PROVIDED “AS IS,” AND
> of the technology described in         YOU, THE READER, ARE
> this document. Synology                ASSUMING THE ENTIRE
> retains all intellectual property      RISK AS TO ITS QUALITY
> rights associated with the             AND ACCURACY. IN NO
> technology described in this           EVENT WILL SYNOLOGY BE
> document. This document is             LIABLE FOR DIRECT,
> intended to assist application         INDIRECT, SPECIAL,
> developers to develop                  INCIDENTAL, OR
> applications only for                  CONSEQUENTIAL
> Synology-labeled computers.            DAMAGES RESULTING
>                                        FROM ANY DEFECT OR
> Every effort has been made to
>                                        INACCURACY IN THIS
> ensure that the information in
>                                        DOCUMENT, even if advised
> this document is accurate.
>                                        of the possibility of such
> Synology is not responsible for
>                                        damages.
> typographical errors.
>                                        THE WARRANTY AND
> Synology Inc.
>                                        REMEDIES SET FORTH
>                                        ABOVE ARE EXCLUSIVE
> 3F-3, No. 106, Chang-An W.
>                                        AND IN LIEU OF ALL
> Rd. Taipei 103, Taiwan
>                                        OTHERS, ORAL OR
> Synology and the Synology              WRITTEN, EXPRESS OR
> logo are trademarks of                 IMPLIED. No Synology dealer,
> Synology Inc., registered in the       agent, or employee is
>                                        authorized to make any
> 
> 2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.
> 
>                                                          2
> Synology Audio Station Lyrics Module Development Guide
> 
> 
> 
> Table of Contents
> 
> Introduction ................................................................................................................................ 4
> 
> Lyrics Module for Audio Station ................................................................................................. 4

## 完整内容

Synology Audio Station Lyrics Module Development Guide




          Synology Audio Station
   Lyrics Module Development Guide




2013-01-11



2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         1
Synology Audio Station Lyrics Module Development Guide


                                       United States and other          modification, extension, or
                                       countries.                       addition to this warranty.

                                       Marvell is registered            Some states do not allow the
Synology Inc.                          trademarks of Marvell            exclusion or limitation of
                                       Semiconductor, Inc. or its       implied warranties or liability
® 2013 Synology Inc.                   subsidiaries in the United       for incidental or consequential
                                       States and other countries.      damages, so the above
All rights reserved.                                                    limitation or exclusion may not
                                       Freescale is registered          apply to you. This warranty
No part of this publication may        trademarks of Freescale          gives you specific legal rights,
be reproduced, stored in a             Semiconductor, Inc. or its       and you may also have other
retrieval system, or transmitted,      subsidiaries in the United       rights which vary from state to
in any form or by any means,           States and other countries.      state.
mechanical, electronic,
photocopying, recording, or            Other products and company
otherwise, without prior written       names mentioned herein are
permission of Synology Inc.,           trademarks of their respective
with the following exceptions:         holders.
Any person is hereby
authorized to store                    Even though Synology has
documentation on a single              reviewed this document,
computer for personal use only         SYNOLOGY MAKES NO
and to print copies of                 WARRANTY OR
documentation for personal             REPRESENTATION, EITHER
use provided that the                  EXPRESS OR IMPLIED,
documentation contains                 WITH RESPECT TO THIS
Synology’s copyright notice.           DOCUMENT, ITS QUALITY,
                                       ACCURACY,
The Synology logo is a                 MERCHANTABILITY, OR
trademark of Synology Inc.             FITNESS FOR A
                                       PARTICULAR PURPOSE. AS
No licenses, express or implied,       A RESULT, THIS DOCUMENT
are granted with respect to any        IS PROVIDED “AS IS,” AND
of the technology described in         YOU, THE READER, ARE
this document. Synology                ASSUMING THE ENTIRE
retains all intellectual property      RISK AS TO ITS QUALITY
rights associated with the             AND ACCURACY. IN NO
technology described in this           EVENT WILL SYNOLOGY BE
document. This document is             LIABLE FOR DIRECT,
intended to assist application         INDIRECT, SPECIAL,
developers to develop                  INCIDENTAL, OR
applications only for                  CONSEQUENTIAL
Synology-labeled computers.            DAMAGES RESULTING
                                       FROM ANY DEFECT OR
Every effort has been made to
                                       INACCURACY IN THIS
ensure that the information in
                                       DOCUMENT, even if advised
this document is accurate.
                                       of the possibility of such
Synology is not responsible for
                                       damages.
typographical errors.
                                       THE WARRANTY AND
Synology Inc.
                                       REMEDIES SET FORTH
                                       ABOVE ARE EXCLUSIVE
3F-3, No. 106, Chang-An W.
                                       AND IN LIEU OF ALL
Rd. Taipei 103, Taiwan
                                       OTHERS, ORAL OR
Synology and the Synology              WRITTEN, EXPRESS OR
logo are trademarks of                 IMPLIED. No Synology dealer,
Synology Inc., registered in the       agent, or employee is
                                       authorized to make any

2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         2
Synology Audio Station Lyrics Module Development Guide



Table of Contents

Introduction ................................................................................................................................ 4

Lyrics Module for Audio Station ................................................................................................. 4

      AUM Module Content ......................................................................................................... 4


             Content of INFO .......................................................................................................... 5


             Lyric.php ...................................................................................................................... 5


      Methods to Add Search Results ......................................................................................... 8


      Pack the AUM module ........................................................................................................ 9


Apply Your Lyrics Module .......................................................................................................... 9

Restricted Runtime Environment .............................................................................................. 11

      Minimal Privilege ............................................................................................................... 11


      Restricted File Access ....................................................................................................... 11


Document Revision History ..................................................................................................... 12




2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                                      3
Synology Audio Station Lyrics Module Development Guide




Introduction

On the Synology DiskStation with Audio Station 5.0 and onward, 3rd-party developers are allowed to
develop lyrics modules for Audio Station to search lyrics from external sites.
This document is to provide guidelines to develop lyrics modules for Audio Station. Developers are
encouraged to have PHP programming experience before reading this document.




Lyrics Module for Audio Station

AUM Module Content
On Audio Station 5.0 and onward, users are allowed to install lyrics modules onto Audio Station
with .aum file extension. An aum module is actually a normal unix .tgz or .tar.gz archive. For example, if
you have an aum module named lyricwiki.aum, after extracting the module, you will see the following
files in the current directory:

    DiskStation> tar zxf lyricwiki.aum

    DiskStation> ls -l

    -rwxr-xr-x          1 root          root                 200 Nov 28 20:59 INFO

    -rwxr-xr-x          1 root          root                 1912 Nov 28 20:59 lyric.php


INFO
This is a mandatory file for module configuration. It defines the name of the module and describes how to
locate the actual PHP module to search lyrics.

lyric.php
This is the actual PHP module which searches lyrics when being loaded by Audio Station.




2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         4
Synology Audio Station Lyrics Module Development Guide



Content of INFO
The content of INFO is described by a JSON format using UTF-8 encoding and usually looks like below:

    {

    "name": "lyricwiki",

    "displayname": "LyricWiki",

    "description": "lyrics.wikia.com",

    "version": "1.0",

    "module": "lyric.php",

    "type": "lyric",

    "class": "LyricWiki"

    }


Table 1. INFO file definition

          Key                                         Description                                  Remarks

                          The unique name of the lyrics module among all Audio Station
                          modules. The name must be one and only. If the name of the new
         name                                                                                     Mandatory
                          aum conflicts with that of the existing one, the newly-added aum
                          cannot be installed.

    displayname           Texts displayed in the Lyrics Plugin settings of Audio Station.         Mandatory

                          The description shown in the Lyrics Plugin settings of Audio
    description                                                                                  Recommended
                          Station.

        version           The version number of the lyrics module.                                Mandatory

                          The file name of the PHP module that performs lyrics search action.
        module                                                                                    Mandatory
                          Usually it is lyric.php, but you can use other file names.

         type             The module type. Currently only "lyrics" is supported.                  Mandatory

                          The unique PHP class name within lyric.php among all lyrics
                          modules. The class name must be one and only. If the class of
        class                                                                                     Mandatory
                          the new aum conflicts with that of the existing one, the newly-added
                          aum cannot be installed.



Lyric.php
Lyric.php is the PHP script that defines a PHP class performing lyrics search action. The class should
include two mandatory methods which are used to communicate with Audio Station. Table 2, “Mandatory
methods in lyric.php and arguments” explains the details of these two mandatory methods.
The content of lyric.php looks like below:




2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         5
Synology Audio Station Lyrics Module Development Guide



    <?php

    class LyricWiki {

         private $apiUrl = 'http://lyrics.wikia.com/api.php';

         public function __construct() {

         }

         public function getLyricsList($artist, $title, $info) {

               $count = 0;




               $searchUrl = sprintf(

                    "%s?artist=%s&song=%s&fmt=realjson",

                    $this->apiUrl,

                    urlencode($artist),

                    urlencode($title)

               );




               $content = $this->getContent($searchUrl);




               $obj = json_decode($content, TRUE);

               if ($obj['lyrics'] !== 'Not found') {

                    $id = $obj['lyrics'];

                    $info->addTrackInfoToList(

                         $obj['artist'],

                         $obj['song'],

                         $id,

                         $obj['lyrics']

                    );




                    $count = 1;

               }

2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         6
Synology Audio Station Lyrics Module Development Guide




               return $count;

         }

         public function getLyrics($id, $info) {

               $lyric = $this->getLyricById($id);

               $info->addLyrics($lyric, $id);

               return true;

         }

         private function getContent($url) {

               $result = '';

               // using curl to get content from url

               return $result;

         }

         private function getLyricById($id) {

               $lyric = '';

               // using id to get lyric content

               return $lyric;

         }

    }




2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         7
Synology Audio Station Lyrics Module Development Guide



Table 2. Mandatory methods in lyric.php and arguments

      Method                          Argument                                          Description

                      $artist: string
                      Artist name from the music info.
                      $title: string
                      Song title from the music info.                 The method is called to search lyrics by the
                                                                      given artist and title. Usually, this method will
  getLyricsList       $info: object                                   send an HTTP request to get lyrics search
                      The plugin class instance.                      result, parse the result, and add it by using
                                                                      addTrackInfoToList().
                      Return value: integer
                      Returns the number of results
                      successfully parsed and added of the
                      plugin.

                      $id: string
                                                                      The method is called after results are returned
                      Id from the search result.
                                                                      from getLyricsList(). The id value filled
                      $info: object                                   in getLyricsList() will be passed to this
    getLyrics         The plugin class instance.                      method. Usually, this method will send an
                                                                      HTTP request to get lyrics content, parse it to a
                      Return value: boolean
                                                                      human readable text, and add the lyrics by
                      Shows whether the lyrics are successfully
                                                                      using addLyrics().
                      retrieved or not.



Methods to Add Search Results
Audio Station provides methods to add the lyrics search result. Please see Table 3, “Methods to add
results into final result set” for detailed method explanation.

Table 3. Methods to add results to Audio Station’s final result set

         Method                                    Argument                                     Description

                             $artist: string
                             Artist of the song
                             $title: string                                         This method is used to add lyrics
                             Title of the song                                      search result to the list.

          $info              $id: string
                             Id of the song will be passed to                       Usage
          ->                 getLyrics()later. Usually this id value would
  addTrackInfoToList         be set as a URL of the lyrics page.                    $info ->
                                                                                    addTrackInfoToList
                             $partialLyrics: string                                 ($artist, $title, $id,
                             Optional. Some lyrics sites provide partial lyrics     $partialLyric)
                             for preview in the search result. This value will be
                             displayed when you search lyrics manually via
                             the Song information dialog.

                                                                                    This method is used to set the
                                                                                    parsed lyrics content.
                             $lyric: string
          $info
                             Human readable text of lyrics.
          ->
                             $id: string                                            Usage
       addLyrics
                             Song id passed from getLyrics()
                                                                                    $info -> addLyrics ($lyric,
                                                                                    $id)




2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         8
Synology Audio Station Lyrics Module Development Guide




Pack the AUM module
Module developers can use the following command to pack the .aum module:

    linux> tar zcf mymodule.aum INFO lyric.php




Apply Your Lyrics Module

When the .aum module is completed, follow the steps below to add it to your Audio Station.
1 Open Audio Station, and click the Settings button.




2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         9
Synology Audio Station Lyrics Module Development Guide


2 In the window that appears, click Lyrics Plugin > Add.




3 Specify the path of your .aum file, and click Add to add the lyrics module to the list.




4 The lyrics module is added to the list. Now you can search lyrics with the newly-added lyrics module.




2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         10
Synology Audio Station Lyrics Module Development Guide




Restricted Runtime Environment

PHP scripts in Audio Station search module are run within a very restricted environment to protect
Synology DiskStation from malicious scripts. The following restrictions apply to any PHP scripts run by
Audio Station:


Minimal Privilege
Audio Station lyrics module is run using "nobody" privilege.


Restricted File Access
Audio Station lyrics module cannot access files stored in shared folders and system configuration
directories.




2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         11
Synology Audio Station Lyrics Module Development Guide




Document Revision History

This table describes the changes to the Synology Audio Station Lyrics Module Development Guide.

           Date             Description

           2013-01-08       First creation of this document




2013-01-11 | ® 2013 Synology Inc. All Rights Reserved.

                                                         12


---

[返回目录](README.md)
